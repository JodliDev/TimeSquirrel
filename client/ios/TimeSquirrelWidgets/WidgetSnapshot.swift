import Foundation
import SwiftUI

/// Shared with the app, which writes the snapshot (homeWidgetAppGroupId in lib/home_widgets/home_widget_service.dart)
let appGroupId = "group.at.jodlidev.timesquirrel.client"

/// The data the app writes for the widgets (see lib/home_widgets/home_widget_data.dart, keep the keys in sync)
/// and what a widget shows at a given time.
struct WidgetSnapshot: Decodable {
  struct Recording: Decodable {
    let project: String
    let description: String?
    let payment: String?
    /// Milliseconds since the epoch
    let start: Double
    let canStop: Bool

    var startDate: Date { Date(timeIntervalSince1970: start / 1000) }
  }

  struct Timeblock: Decodable {
    let project: String
    let description: String?
    let start: Double
    let end: Double

    var startDate: Date { Date(timeIntervalSince1970: start / 1000) }
    var endDate: Date { Date(timeIntervalSince1970: end / 1000) }
  }

  struct Task: Decodable, Identifiable {
    let id: String
    let title: String
    let done: Bool
    /// `YYYY-MM-DD`, the first day the task is shown on (nil: always)
    let begin: String?
    let canEdit: Bool
  }

  struct Project: Decodable, Identifiable {
    let id: String
    let name: String
    /// ARGB
    let color: Int64
    let payment: String?
    let canStart: Bool
    let tasks: [Task]

    var swiftUIColor: Color { Color(argb: color) }
  }

  /// What a widget shows: the same as the recording controls of the home screen
  struct State {
    let project: Project?
    let recording: Recording?
    let description: String?
    let payment: String?

    var isRecording: Bool { recording != nil }
    /// Without a project, or without the permission of the team, the app explains what is missing
    var canToggle: Bool { recording?.canStop ?? project?.canStart ?? false }
  }

  static let supportedVersion = 1
  static let key = "snapshot"

  let version: Int
  let recording: Recording?
  let timeblocks: [Timeblock]
  let projects: [Project]
  /// The project that was selected last in the recording controls of the app
  let lastSelectedProject: String?
  let strings: [String: String]

  /// The snapshot written by the app, nil if the app did not write one yet
  static func load() -> WidgetSnapshot? {
    guard let raw = UserDefaults(suiteName: appGroupId)?.string(forKey: key), let data = raw.data(using: .utf8) else {
      return nil
    }
    guard let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
      snapshot.version == supportedVersion
    else { return nil }
    return snapshot
  }

  func string(_ key: String) -> String { strings[key] ?? "" }

  func project(_ id: String?) -> Project? {
    guard let id else { return nil }
    return projects.first { $0.id == id }
  }

  /// The first timeblock whose time range contains [date] (like findActiveTimeblock in the app)
  func activeTimeblock(at date: Date) -> Timeblock? {
    timeblocks.first { $0.startDate <= date && date < $0.endDate }
  }

  /// The running recording, otherwise the project chosen for the widget ([chosenProjectId], nil for the current project),
  /// otherwise the project of the active timeblock, otherwise the project that was selected last in the app.
  func state(chosenProjectId: String?, at date: Date) -> State {
    if let recording {
      return State(project: project(recording.project), recording: recording, description: recording.description, payment: recording.payment)
    }
    let timeblock = activeTimeblock(at: date)
    let project = project(chosenProjectId) ?? project(timeblock?.project) ?? project(lastSelectedProject)
    // The description of the timeblock only fits if the widget shows its project
    let description = project != nil && timeblock?.project == project?.id ? timeblock?.description : nil
    return State(project: project, recording: nil, description: description, payment: project?.payment)
  }

  /// Tasks of [project] that have begun on the day of [date] (like the task list of the home screen)
  func visibleTasks(of project: Project, at date: Date) -> [Task] {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    let day = formatter.string(from: date)
    return project.tasks.filter { $0.begin == nil || $0.begin! <= day }
  }

  /// The times at which a widget shows something else without new data: when a timeblock starts or ends,
  /// and at midnight (tasks with a begin date)
  func changeDates(after date: Date) -> [Date] {
    var dates = Set<Date>()
    for block in timeblocks {
      dates.insert(block.startDate)
      dates.insert(block.endDate)
    }
    var day = Calendar.current.startOfDay(for: date)
    for _ in 0..<7 {
      day = Calendar.current.date(byAdding: .day, value: 1, to: day)!
      dates.insert(day)
    }
    return dates.filter { $0 > date }.sorted()
  }
}

/// Taps on the widgets. Background actions run handleHomeWidgetAction in lib/home_widgets/home_widget_data.dart
/// (keep the uris in sync), the others open the app.
enum WidgetActions {
  /// Starts a recording for [projectId] (the active timeblock if nil), or stops the running recording
  static func toggleRecording(projectId: String?) -> URL { url("toggle-recording", ["project": projectId]) }

  /// Marks the task [taskId] as done or not done
  static func toggleTask(taskId: String) -> URL { url("toggle-task", ["task": taskId]) }

  /// Opens the home screen with [projectId] selected in the recording controls.
  /// The `homeWidget` parameter tells home_widget that the app was opened by a widget.
  static func open(projectId: String?) -> URL { url("open", ["project": projectId, "homeWidget": ""]) }

  private static func url(_ host: String, _ parameters: [String: String?]) -> URL {
    var components = URLComponents()
    components.scheme = "timesquirrel"
    components.host = host
    // The path makes Flutter route deep links to the home screen
    components.path = "/"
    let items = parameters.compactMap { key, value in value.map { URLQueryItem(name: key, value: $0) } }
    components.queryItems = items.isEmpty ? nil : items.sorted { $0.name < $1.name }
    return components.url!
  }
}

extension Color {
  init(argb: Int64) {
    let value = UInt32(truncatingIfNeeded: argb)
    self.init(
      .sRGB,
      red: Double((value >> 16) & 0xFF) / 255,
      green: Double((value >> 8) & 0xFF) / 255,
      blue: Double(value & 0xFF) / 255,
      opacity: Double((value >> 24) & 0xFF) / 255
    )
  }

  /// Button color without a project (brandOrange in lib/theme.dart)
  static let brand = Color(argb: 0xFFE8_742B)
}
