// Flutter's multi-window API is still experimental and only available as internal API
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'dart:ui' show AppExitType;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/src/foundation/_features.dart' as flutter_features;
import 'package:flutter/src/widgets/_window.dart' as flutter_window;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nativeapi/nativeapi.dart' show DisplayManager;
import 'package:window_manager/window_manager.dart' as wm;
import 'package:window_manager/windowing.dart';

import '../floating_notification_provider.dart';
import 'floating_window_content.dart';

const _appTitle = 'TimeSquirrel';
const _mainWindowSize = Size(800, 600);
/// Distance of the floating window to the edges of the screen when it is opened
const _floatingWindowMargin = 16.0;

/// Messages from the native runner (see `macos/Runner/AppDelegate.swift`)
const _appChannel = MethodChannel('time_squirrel/app');

/// Whether the app manages its own windows (the main window and the floating window).
/// The native runner of these platforms only starts the Flutter engine without creating a window.
bool get usesDesktopWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

/// Enables Flutter's (experimental) multi-window API. Has to be called before the binding is initialized.
void enableDesktopWindows() {
  flutter_features.isWindowingEnabled = true;
}

/// The root widget on platforms that [usesDesktopWindows]:
/// shows [child] in the main window, and a floating window while [floatingNotificationStateProvider] is not null.
///
/// Closing the main window while the floating window is open only hides the main window.
/// It is shown again when the app is reopened (e.g. by clicking its dock icon).
class DesktopWindows extends ConsumerStatefulWidget {
  final Widget child;

  const DesktopWindows({super.key, required this.child});

  @override
  ConsumerState<DesktopWindows> createState() => _DesktopWindowsState();
}

class _DesktopWindowsState extends ConsumerState<DesktopWindows> {
  late final flutter_window.WindowController _mainWindow = flutter_window.WindowController(
    size: _mainWindowSize,
    title: _appTitle,
    delegate: _MainWindowDelegate(onCloseRequested: _onMainWindowCloseRequested),
  );
  late final wm.Window? _mainNativeWindow = _mainWindow.nativeWindow;

  flutter_window.WindowController? _floatingWindow;
  wm.Window? _floatingNativeWindow;

  @override
  void initState() {
    super.initState();
    _appChannel.setMethodCallHandler(_handleAppMessage);
    ref.listenManual(
      floatingNotificationStateProvider.select((state) => state != null),
      (_, isVisible) => isVisible ? _openFloatingWindow() : _closeFloatingWindow(),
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
    _closeFloatingWindow();
    _mainNativeWindow?.dispose();
    _mainWindow.destroy();
    super.dispose();
  }

  Future<void> _handleAppMessage(MethodCall call) async {
    if (call.method == 'reopen') {
      _mainNativeWindow?.show();
      _mainNativeWindow?.focus();
    }
  }

  void _onMainWindowCloseRequested() {
    if (_floatingWindow != null) {
      _mainNativeWindow?.hide();
    } else {
      _mainWindow.destroy();
    }
  }

  void _openFloatingWindow() {
    if (_floatingWindow != null) {
      return;
    }
    final controller = flutter_window.WindowController(
      size: floatingWindowSize,
      title: _appTitle,
      delegate: _FloatingWindowDelegate(),
    );
    final window = controller.nativeWindow;
    if (window != null) {
      window.setFrameless(true);
      // Without a title bar, the content fills the whole frame (that still has the height of the title bar)
      controller.setSize(floatingWindowSize);
      window.isResizable = false;
      window.isMinimizable = false;
      window.isMaximizable = false;
      window.isFullScreenable = false;
      window.isAlwaysOnTop = true;
      window.isVisibleOnAllWorkspaces = true;
      window.setVisibleOnFullScreen(true);
      _moveToTopRight(window);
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      window?.dispose();
      controller.destroy();
    });
  }

  void _moveToTopRight(wm.Window window) {
    final workArea = DisplayManager.instance.getPrimary()?.workArea;
    if (workArea == null) {
      return;
    }
    window.position = Offset(
      workArea.x + workArea.width - floatingWindowSize.width - _floatingWindowMargin,
      workArea.y + _floatingWindowMargin,
    ).toNative();
  }

  @override
  Widget build(BuildContext context) {
    final floatingWindow = _floatingWindow;
    return ViewCollection(
      views: [
        flutter_window.Window(controller: _mainWindow, child: widget.child),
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
  void onWindowCloseRequested(flutter_window.WindowController controller) => onCloseRequested();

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
