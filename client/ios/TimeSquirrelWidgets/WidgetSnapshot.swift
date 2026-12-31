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

    func isActive(at date: Date) -> Bool { startDate <= date && date < endDate }
  }

  struct Task: Decodable, Identifiable {
    let id: String
    let title: String
    let done: Bool
    /// Missing in snapshots of older versions of the app
    let tags: [String]?
    /// `YYYY-MM-DD`, the first day the task is shown on (nil: always)
    let begin: String?
    let canEdit: Bool
  }

  /// The tasks with [tag], or the ones without tags if it is nil
  struct TaskGroup {
    let tag: String?
    let tasks: [Task]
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

    /// Whether texts on the color are dark, like in the calendar of the app (ThemeData.estimateBrightnessForColor)
    var isLight: Bool {
      func linear(_ shift: Int64) -> Double {
        let value = Double((color >> shift) & 0xFF) / 255
        return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
      }
      let luminance = 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
      return pow(luminance + 0.05, 2) > 0.15
    }
  }

  /// The timeblocks of a day
  struct AgendaDay {
    let date: Date
    let timeblocks: [Timeblock]

    /// The time (see [WidgetActions.showTime]) at which the app is opened for this day: the start of the first timeblock,
    /// or 9:00
    var openTime: Double {
      timeblocks.first?.start
        ?? Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: date)!.timeIntervalSince1970 * 1000
    }
  }

  /// What a widget shows: the same as the recording controls of the home screen
  struct State {
    let project: Project?
    let recording: Recording?
    let description: String?
    let payment: String?
    /// A recording of a project that the widget does not show is running
    var isOtherRecording = false

    var isRecording: Bool { recording != nil }
    /// False without a project, without the permission of the team, or while another project is recorded
    var canToggle: Bool { !isOtherRecording && (recording?.canStop ?? project?.canStart ?? false) }
  }

  static let supportedVersion = 1
  static let key = "snapshot"

  let version: Int
  /// The language of the texts. Missing in snapshots of older versions of the app
  let locale: String?
  /// 1 (Monday) to 7 (Sunday), nil if the user did not choose one in the app
  let firstDayOfWeek: Int?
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
    timeblocks.first { $0.isActive(at: date) }
  }

  /// The first [maxTimeblocks] timeblocks of the project [projectId] (nil for all projects) that did not end at [date],
  /// grouped by day. Days without timeblocks are left out.
  func agenda(projectId: String?, at date: Date, maxTimeblocks: Int) -> [AgendaDay] {
    let upcoming = timeblocks.lazy.filter { $0.endDate > date && (projectId == nil || $0.project == projectId) }
    // Timeblocks do not span over midnight
    let days = Dictionary(grouping: upcoming.prefix(maxTimeblocks)) { Calendar.current.startOfDay(for: $0.startDate) }
    return days.sorted { $0.key < $1.key }.map { AgendaDay(date: $0.key, timeblocks: $0.value) }
  }

  /// "Today", "Tomorrow" or the date of [day], for a widget that is shown at [date]
  func dayName(_ day: Date, at date: Date) -> String {
    let today = Calendar.current.startOfDay(for: date)
    switch Calendar.current.dateComponents([.day], from: today, to: day).day {
    case 0: return string("today")
    case 1: return string("tomorrow")
    default:
      return format(day, .dateTime.weekday(.wide).day().month(.abbreviated))
    }
  }

  /// [day] in the language of the texts
  func format(_ day: Date, _ style: Date.FormatStyle) -> String {
    day.formatted(locale.map { style.locale(Locale(identifier: $0)) } ?? style)
  }

  /// The calendar with the first day of the week that was chosen in the app
  private var calendar: Calendar {
    var calendar = Calendar.current
    if let firstDayOfWeek {
      // Sunday is 1
      calendar.firstWeekday = firstDayOfWeek % 7 + 1
    }
    return calendar
  }

  /// The days of the calendar week of [date], with the timeblocks of the project [projectId] (nil for all projects)
  func week(projectId: String?, at date: Date) -> [AgendaDay] {
    let calendar = calendar
    let firstDay = calendar.dateInterval(of: .weekOfYear, for: date)!.start
    let timeblocksByDay = Dictionary(grouping: timeblocks.filter { projectId == nil || $0.project == projectId }) {
      calendar.startOfDay(for: $0.startDate)
    }
    return (0..<7).map { offset in
      let day = calendar.date(byAdding: .day, value: offset, to: firstDay)!
      return AgendaDay(date: day, timeblocks: timeblocksByDay[calendar.startOfDay(for: day)] ?? [])
    }
  }

  /// The timeblocks of the project [projectId] (nil for all projects) on the day of [date]
  func day(projectId: String?, at date: Date) -> AgendaDay {
    week(projectId: projectId, at: date).first { calendar.isDate($0.date, inSameDayAs: date) }!
  }

  /// All weeks (see [week]) with days of the month of [date]
  func month(projectId: String?, at date: Date) -> [[AgendaDay]] {
    let calendar = calendar
    let month = calendar.dateInterval(of: .month, for: date)!
    var weeks: [[AgendaDay]] = []
    var weekStart = calendar.dateInterval(of: .weekOfYear, for: month.start)!.start
    while weekStart < month.end {
      weeks.append(week(projectId: projectId, at: weekStart))
      weekStart = calendar.date(byAdding: .day, value: 7, to: weekStart)!
    }
    return weeks
  }

  /// The running recording, otherwise the project chosen for the widget ([chosenProjectId], nil for the current project),
  /// otherwise the project of the active timeblock, otherwise the project that was selected last in the app.
  /// With [keepsChosenProject], the project chosen for the widget comes before the running recording.
  func state(chosenProjectId: String?, keepsChosenProject: Bool = false, at date: Date) -> State {
    let chosenProject = project(chosenProjectId)
    let isOtherRecording =
      keepsChosenProject && recording != nil && chosenProject != nil && chosenProject?.id != recording?.project
    if let recording, !isOtherRecording {
      return State(project: project(recording.project), recording: recording, description: recording.description, payment: recording.payment)
    }
    let timeblock = activeTimeblock(at: date)
    let project = chosenProject ?? project(timeblock?.project) ?? project(lastSelectedProject)
    // The description of the timeblock only fits if the widget shows its project
    let description = project != nil && timeblock?.project == project?.id ? timeblock?.description : nil
    return State(
      project: project, recording: nil, description: description, payment: project?.payment,
      isOtherRecording: isOtherRecording)
  }

  /// Open tasks of [project] that have begun on the day of [date] (done tasks are left out, unlike the task list of the
  /// home screen)
  func visibleTasks(of project: Project, at date: Date) -> [Task] {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    let day = formatter.string(from: date)
    return project.tasks.filter { !$0.done && ($0.begin == nil || $0.begin! <= day) }
  }

  /// [visibleTasks] grouped like the task list of the app: first the tasks without tags, then a group for every tag
  /// (sorted alphabetically). A task with several tags is in each of their groups.
  func taskGroups(of project: Project, at date: Date) -> [TaskGroup] {
    let tasks = visibleTasks(of: project, at: date)
    let tags = Set(tasks.flatMap { $0.tags ?? [] }).sorted { ($0.lowercased(), $0) < ($1.lowercased(), $1) }
    return [TaskGroup(tag: nil, tasks: tasks.filter { $0.tags?.isEmpty ?? true })]
      + tags.map { tag in TaskGroup(tag: tag, tasks: tasks.filter { $0.tags?.contains(tag) ?? false }) }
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
/// (keep the uris in sync). Only [addTask] and [showTime] open the app.
enum WidgetActions {
  /// Stops the running recording if the button shows one ([isRecording]), or starts one for [projectId] (the active
  /// timeblock if nil)
  static func toggleRecording(projectId: String?, isRecording: Bool) -> URL {
    url("toggle-recording", ["action": isRecording ? "stop" : "start", "project": projectId])
  }

  /// Marks the task [taskId] as done or not done
  static func toggleTask(taskId: String) -> URL { url("toggle-task", ["task": taskId]) }

  /// Opens the app with the dialog to add a task to [projectId], as widgets can not show dialogs (a Link, handled by
  /// homeWidgetRequestProvider in lib/home_widgets/home_widget_service.dart). home_widget only passes on urls with the
  /// parameter homeWidget.
  static func addTask(projectId: String) -> URL { url("add-task", ["homeWidget": "", "project": projectId]) }

  /// Opens the app with the day view of the calendar at [time] (a Link, like [addTask])
  static func showTime(_ time: Double) -> URL { url("show-time", ["homeWidget": "", "time": String(Int64(time))]) }

  private static func url(_ host: String, _ parameters: [String: String?]) -> URL {
    var components = URLComponents()
    components.scheme = "timesquirrel"
    components.host = host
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
