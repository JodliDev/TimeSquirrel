// Flutter's multi-window API is still experimental and only available as internal API
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:ui' show AppExitType, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart' as flutter_features;
import 'package:flutter/src/widgets/_window.dart' as flutter_window;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nativeapi/nativeapi.dart' show DisplayManager, Point;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart' as wm;
import 'package:window_manager/windowing.dart';

import '../../providers/close_to_tray_provider.dart';
import '../floating_notification_provider.dart';
import 'app_tray.dart';
import 'floating_window_content.dart';
import '../../task_reminders/in_app_task_reminders.dart';

const _appTitle = 'TimeSquirrel';
const _mainWindowSize = Size(800, 600);

/// Distance of the floating window to the edges of the screen when it is opened
const _floatingWindowMargin = 16.0;

/// How much of the floating window has to be inside a screen for its remembered position to be used
const _floatingWindowMinVisible = Size(48, 24);

/// The floating window position is only saved once it has stopped moving for this long
const _savePositionDelay = Duration(milliseconds: 500);
const _floatingWindowXKey = 'floatingWindowX';
const _floatingWindowYKey = 'floatingWindowY';

@ffi.Native<ffi.Void Function()>(symbol: 'gdk_gl_context_clear_current')
external void _clearCurrentGdkGlContext();

typedef _EglGetCurrentDisplayNative = ffi.Pointer<ffi.Void> Function();
typedef _EglGetCurrentDisplayDart = ffi.Pointer<ffi.Void> Function();
typedef _EglMakeCurrentNative = ffi.Uint32 Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
);
typedef _EglMakeCurrentDart = int Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
);

final _eglLibrary = ffi.DynamicLibrary.open('libEGL.so.1');
final _eglGetCurrentDisplay = _eglLibrary.lookupFunction<
    _EglGetCurrentDisplayNative,
    _EglGetCurrentDisplayDart>('eglGetCurrentDisplay');
final _eglMakeCurrent =
    _eglLibrary.lookupFunction<_EglMakeCurrentNative, _EglMakeCurrentDart>(
        'eglMakeCurrent');

void _clearCurrentEglContext() {
  final display = _eglGetCurrentDisplay();
  if (display != ffi.nullptr &&
      _eglMakeCurrent(display, ffi.nullptr, ffi.nullptr, ffi.nullptr) == 0) {
    throw StateError(
        'Unable to release the current EGL context for the Linux floating window.');
  }
}

/// Native-runner messages and commands (see `macos/Runner/AppDelegate.swift`).
const _appChannel = MethodChannel('time_squirrel/app');

/// Whether the app uses [DesktopWindows] for the tray, reminders and floating window.
/// Linux keeps its main window in the native runner's implicit Flutter view.
bool get usesDesktopWindows =>
    !kIsWeb &&
    (_isMacOS || defaultTargetPlatform == TargetPlatform.windows || _isLinux);

bool get _isMacOS => defaultTargetPlatform == TargetPlatform.macOS;
bool get _isLinux => defaultTargetPlatform == TargetPlatform.linux;

/// Enables Flutter's (experimental) multi-window API. Has to be called before the binding is initialized.
void enableDesktopWindows() {
  flutter_features.isWindowingEnabled = true;
}

/// The root widget on platforms that [usesDesktopWindows]:
/// shows [child] in the main window, and a floating window while [floatingNotificationStateProvider] is not null.
///
/// Also shows the tray icon and the task reminders (see [inAppTaskRemindersProvider]). If [closeToTrayProvider] is enabled, closing the main window only hides it
/// and the app keeps running (in the tray, and in the floating window if it is shown).
/// The main window is shown again from the tray icon, or on macOS also when the app is reopened (e.g. from the dock).
/// Otherwise, closing the main window closes the app.
class DesktopWindows extends ConsumerStatefulWidget {
  final Widget child;

  const DesktopWindows({super.key, required this.child});

  @override
  ConsumerState<DesktopWindows> createState() => _DesktopWindowsState();
}

class _DesktopWindowsState extends ConsumerState<DesktopWindows> {
  late final flutter_window.WindowController? _mainWindow = _isLinux
      ? null
      : flutter_window.WindowController(
          size: _mainWindowSize,
          title: _appTitle,
          delegate: _MainWindowDelegate(
              onCloseRequested: _onMainWindowCloseRequested),
        );
  late final wm.Window? _mainNativeWindow = _mainWindow?.nativeWindow;

  flutter_window.WindowController? _floatingWindow;
  wm.Window? _floatingNativeWindow;

  late final AppTray _tray;

  SharedPreferences? _prefs;
  late final wm.ListenerId _windowListenerId;
  Timer? _savePositionTimer;

  @override
  void initState() {
    super.initState();
    _appChannel.setMethodCallHandler(_handleAppMessage);
    _windowListenerId = wm.WindowManager.instance.addListener(_onWindowEvent);
    _tray = AppTray.show(onOpen: _showMainWindow, onClose: _closeApp);
    // Loads the setting, so it is available when the main window is closed
    ref.listenManual(closeToTrayProvider, (_, closeToTray) {
      if (_isLinux) {
        unawaited(_appChannel.invokeMethod<void>(
            'setCloseToTray', closeToTray.value ?? false));
      }
    }, fireImmediately: true);
    // Shows the task reminders as long as the app is running (the main window might be hidden)
    ref.listenManual(inAppTaskRemindersProvider, (_, __) {},
        fireImmediately: true);
    ref.listenManual(
      floatingNotificationStateProvider.select((state) => state != null),
      (_, isVisible) =>
          isVisible ? _openFloatingWindow() : _closeFloatingWindow(),
    );
    // setState() can not be called during initState()
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(floatingNotificationStateProvider) != null) {
        _openFloatingWindow();
      }
    });
  }

  @override
  void dispose() {
    _appChannel.setMethodCallHandler(null);
    wm.WindowManager.instance.removeListener(_windowListenerId);
    _savePositionTimer?.cancel();
    _tray.dispose();
    _closeFloatingWindow();
    if (!_isLinux) {
      _mainNativeWindow?.dispose();
      _mainWindow?.destroy();
    }
    super.dispose();
  }

  Future<void> _handleAppMessage(MethodCall call) async {
    if (call.method == 'reopen') {
      _showMainWindow();
    }
  }

  void _showMainWindow() {
    if (_isLinux) {
      unawaited(_appChannel.invokeMethod<void>('showMainWindow'));
    } else {
      _mainNativeWindow?.show();
      _mainNativeWindow?.focus();
    }
  }

  /// Closes the app, using the native GTK application lifecycle on Linux.
  void _closeApp() {
    if (_isLinux) {
      unawaited(_appChannel.invokeMethod<void>('quit'));
    } else {
      _mainWindow?.destroy();
    }
  }

  void _onMainWindowCloseRequested() {
    if (ref.read(closeToTrayProvider).value ?? false) {
      _mainNativeWindow?.hide();
    } else {
      _closeApp();
    }
  }

  /// Remembers the position of the floating window when the user moves it
  void _onWindowEvent(wm.WindowEvent event) {
    if (event is! wm.WindowMovedEvent ||
        event.windowId != _floatingNativeWindow?.id) {
      return;
    }
    final position = event.newPosition;
    _savePositionTimer?.cancel();
    _savePositionTimer = Timer(_savePositionDelay, () {
      _prefs?.setDouble(_floatingWindowXKey, position.x);
      _prefs?.setDouble(_floatingWindowYKey, position.y);
    });
  }

  Future<void> _openFloatingWindow() async {
    // Loaded before the window is created, so it can be opened at its remembered position right away
    _prefs ??= await SharedPreferences.getInstance();
    // The state might have changed while waiting
    if (!mounted ||
        _floatingWindow != null ||
        ref.read(floatingNotificationStateProvider) == null) {
      return;
    }
    if (_isLinux) {
      _clearCurrentGdkGlContext();
    }
    final controller = flutter_window.WindowController(
      size: floatingWindowSize,
      title: _appTitle,
      delegate: _FloatingWindowDelegate(),
    );
    if (_isLinux) {
      _clearCurrentEglContext();
    }
    final window = controller.nativeWindow;
    if (window != null) {
      window.setFrameless(true);
      // Without a title bar, the content fills the whole frame (that still has the height of the title bar)
      controller.setSize(floatingWindowSize);
      // On Linux, GTK would size a window that is not resizable by its own preferred height (200 px) instead.
      // Without a frame, the window can not be resized by the user there anyway.
      if (defaultTargetPlatform != TargetPlatform.linux) {
        window.isResizable = false;
      }
      window.isMinimizable = false;
      window.isMaximizable = false;
      window.isFullScreenable = false;
      window.isAlwaysOnTop = true;
      // On all workspaces: macOS and Linux (X11). Over full screen apps: macOS only.
      // On Wayland, the compositor also ignores isAlwaysOnTop and the position.
      window.isVisibleOnAllWorkspaces = true;
      window.setVisibleOnFullScreen(true);
      if (!_isMacOS) {
        // The main window already has a taskbar button (on macOS, windows have no taskbar buttons of their own)
        window.isVisibleInTaskbar = false;
      }
      window.position = _savedFloatingWindowPosition() ??
          _topRightPosition() ??
          window.position;
    }
    setState(() {
      _floatingWindow = controller;
      _floatingNativeWindow = window;
    });
  }

  void _closeFloatingWindow() {
    final controller = _floatingWindow;
    final window = _floatingNativeWindow;
    if (controller == null) {
      return;
    }
    // The window has to be removed from the widget tree before it is destroyed
    if (mounted) {
      setState(() {
        _floatingWindow = null;
        _floatingNativeWindow = null;
      });
    }
    // Destroyed after the frame (that removes it), but not during it: on macOS, destroying a window draws a frame
    // synchronously, which fails if it happens inside a frame (e.g. in a post frame callback).
    // endOfFrame also schedules a frame if none is pending.
    WidgetsBinding.instance.endOfFrame.then((_) => Timer.run(() {
          window?.dispose();
          controller.destroy();
        }));
  }

  /// The remembered position of the floating window, if it is (at least partly) inside one of the screens
  Point? _savedFloatingWindowPosition() {
    final x = _prefs?.getDouble(_floatingWindowXKey);
    final y = _prefs?.getDouble(_floatingWindowYKey);
    if (x == null || y == null) {
      return null;
    }
    final isOnScreen = DisplayManager.instance.getAll().any((display) {
      final area = display.workArea;
      return x + _floatingWindowMinVisible.width >= area.x &&
          x <= area.x + area.width - _floatingWindowMinVisible.width &&
          y >= area.y &&
          y <= area.y + area.height - _floatingWindowMinVisible.height;
    });
    return isOnScreen ? Point(x: x, y: y) : null;
  }

  /// The top right corner of the primary screen
  Point? _topRightPosition() {
    final workArea = DisplayManager.instance.getPrimary()?.workArea;
    if (workArea == null) {
      return null;
    }
    return Point(
      x: workArea.x +
          workArea.width -
          floatingWindowSize.width -
          _floatingWindowMargin,
      y: workArea.y + _floatingWindowMargin,
    );
  }

  @override
  Widget build(BuildContext context) {
    final floatingWindow = _floatingWindow;
    return ViewCollection(
      views: [
        if (_isLinux)
          View(
              view: PlatformDispatcher.instance.implicitView!,
              child: widget.child)
        else
          flutter_window.Window(controller: _mainWindow!, child: widget.child),
        if (floatingWindow != null)
          flutter_window.Window(
            controller: floatingWindow,
            child: FloatingWindowApp(window: _floatingNativeWindow),
          ),
      ],
    );
  }
}

class _MainWindowDelegate with flutter_window.WindowControllerDelegate {
  final VoidCallback onCloseRequested;

  _MainWindowDelegate({required this.onCloseRequested});

  @override
  void onWindowCloseRequested(flutter_window.WindowController controller) =>
      onCloseRequested();

  @override
  void onWindowDestroyed() {
    super.onWindowDestroyed();
    ServicesBinding.instance.exitApplication(AppExitType.required);
  }
}

/// The floating window is only closed by the app (it does not have a close button)
class _FloatingWindowDelegate with flutter_window.WindowControllerDelegate {
  @override
  void onWindowCloseRequested(flutter_window.WindowController controller) {}
}
