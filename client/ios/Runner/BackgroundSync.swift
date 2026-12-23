import BackgroundTasks
import Flutter

/// Syncs with the server while the app is not running (see lib/background_sync/background_sync.dart).
/// Only used on the main thread.
final class BackgroundSync {
  static let shared = BackgroundSync()

  /// Also set in Info.plist (BGTaskSchedulerPermittedIdentifiers)
  private static let taskIdentifier = "at.jodlidev.timesquirrel.client.sync"
  private static let interval: TimeInterval = 6 * 60 * 60
  /// Keep in sync with lib/background_sync/background_sync.dart
  private static let channelName = "at.jodlidev.timesquirrel/background_sync"
  private static let entrypoint = "backgroundSyncMain"

  /// Kept for the lifetime of the process: the database isolate that is shared with the app may belong to it
  private var engine: FlutterEngine?
  private var channel: FlutterMethodChannel?
  /// Whether the Dart code listens to the channel
  private var isReady = false
  /// Completion handlers of the syncs that wait for the Dart code
  private var pending: [(Bool) -> Void] = []

  /// Has to be called before the app finished launching
  func registerTask() {
    BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.taskIdentifier, using: .main) { task in
      self.run(task)
    }
  }

  /// Lets the app (its engine uses `messenger`) schedule and cancel the sync
  func listenToApp(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger).setMethodCallHandler { call, result in
      switch call.method {
      case "schedule":
        self.schedule()
        result(nil)
      case "cancel":
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Replaces the sync that is already scheduled. The app syncs itself when it is opened
  private func schedule() {
    let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
    request.earliestBeginDate = Date(timeIntervalSinceNow: Self.interval)
    do {
      try BGTaskScheduler.shared.submit(request)
    } catch {
      // E.g. on the simulator, or if the user turned off the background app refresh
      NSLog("Could not schedule the background sync: \(error)")
    }
  }

  private func run(_ task: BGTask) {
    // Tasks only run once
    schedule()
    var isCompleted = false
    let complete = { (success: Bool) in
      if isCompleted { return }
      isCompleted = true
      task.setTaskCompleted(success: success)
    }
    // The progress is saved after every request, so the next sync continues where this one stopped
    task.expirationHandler = { DispatchQueue.main.async { complete(false) } }
    sync(completion: complete)
  }

  private func sync(completion: @escaping (Bool) -> Void) {
    if isReady {
      channel?.invokeMethod("sync", arguments: nil) { result in completion(result as? Bool ?? false) }
      return
    }
    pending.append(completion)
    if engine == nil { startEngine() }
  }

  private func startEngine() {
    let engine = FlutterEngine(name: "background_sync", project: nil, allowHeadlessExecution: true)
    self.engine = engine
    engine.run(withEntrypoint: Self.entrypoint)
    GeneratedPluginRegistrant.register(with: engine)
    let channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: engine.binaryMessenger)
    self.channel = channel
    channel.setMethodCallHandler { call, result in
      result(nil)
      guard call.method == "ready" else { return }
      self.isReady = true
      let waiting = self.pending
      self.pending = []
      waiting.forEach { self.sync(completion: $0) }
    }
  }
}
