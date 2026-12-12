import AppIntents
import Foundation
// The widget extension (WIDGET_EXTENSION) only creates the intent, it runs in the app
#if !WIDGET_EXTENSION
import home_widget
#endif

/// Runs a button of a home screen widget in the background (homeWidgetBackgroundCallback in lib/home_widgets).
/// Part of the app and of the widget extension. As a LiveActivityIntent it runs in the process of the app (which is
/// started in the background if needed), where the Flutter engine with the callback is.
@available(iOS 17, *)
public struct BackgroundIntent: LiveActivityIntent {
  static public var title: LocalizedStringResource = "TimeSquirrel widget action"
  static public var isDiscoverable = false

  @Parameter(title: "Widget URI")
  var url: URL?

  @Parameter(title: "AppGroup")
  var appGroup: String?

  public init() {}

  public init(url: URL?, appGroup: String?) {
    self.url = url
    self.appGroup = appGroup
  }

  public func perform() async throws -> some IntentResult {
    #if !WIDGET_EXTENSION
      await HomeWidgetBackgroundWorker.run(url: url, appGroup: appGroup ?? "")
    #endif
    return .result()
  }
}
