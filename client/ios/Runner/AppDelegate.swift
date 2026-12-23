import Flutter
import UIKit
import UserNotifications
import flutter_local_notifications
import home_widget

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // FlutterAppDelegate forwards the notification callbacks to flutter_local_notifications, which shows notifications
    // while the app is in the foreground (willPresent) and handles the notification buttons (didReceive)
    UNUserNotificationCenter.current().delegate = self
    // The buttons of the home screen widgets run in a background engine that needs the plugins as well (iOS 17 and newer).
    // Set at launch, as the app can be started in the background by a widget, without a scene
    if #available(iOS 17, *) {
      HomeWidgetBackgroundWorker.setPluginRegistrantCallback { registry in
        GeneratedPluginRegistrant.register(with: registry)
      }
    }
    BackgroundSync.shared.registerTask()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    // The buttons of the floating notification run in a background engine that needs the plugins as well
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    BackgroundSync.shared.listenToApp(messenger: engineBridge.applicationRegistrar.messenger())
  }
}
