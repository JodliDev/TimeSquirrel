import Cocoa
import FlutterMacOS

/// Only starts the Flutter engine. The windows are created from Dart via Flutter's multi-window API
/// (see `lib/floating_notification/desktop/desktop_windows.dart`).
@main
class AppDelegate: FlutterAppDelegate {
  var engine: FlutterEngine?
  var appChannel: FlutterMethodChannel?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    let engine = FlutterEngine(name: "main", project: nil)
    RegisterGeneratedPlugins(registry: engine)
    appChannel = FlutterMethodChannel(name: "time_squirrel/app", binaryMessenger: engine.binaryMessenger)
    engine.run(withEntrypoint: nil)
    self.engine = engine
  }

  /// The app quits when its main window is destroyed (handled in Dart).
  /// It keeps running when only the floating window is closed while the main window is hidden.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  /// Shows the main window again (e.g. when the dock icon is clicked after the main window was closed)
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    appChannel?.invokeMethod("reopen", arguments: nil)
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
