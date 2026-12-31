import AppIntents
import SwiftUI
import WidgetKit

/// The open tasks of the project, like the task list below the recording controls of the home screen.
/// Shows the project chosen for the widget, also while another project is recorded (then the recording can not be stopped
/// here). Without one, it shows the same project as the recording widget. Tapping a task marks it as done.
/// The header has buttons to start and stop a recording and to add a task to the project.
/// The large widget groups the tasks by tag, tapping the header of a group collapses or expands it.
struct TasksWidget: Widget {
  nonisolated static let kind = "TasksWidget"

  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: Self.kind, intent: SelectProjectIntent.self, provider: SnapshotTimelineProvider()) { entry in
      TasksWidgetView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Tasks")
    .description("The tasks of the current project.")
    .supportedFamilies([.systemMedium, .systemLarge])
  }
}

/// The tags whose groups are collapsed, for each project. Shared by all tasks widgets, as widgets have no id to store
/// something for only one of them.
struct CollapsedTags {
  private static let key = "collapsedTags"

  private(set) var tagsByProject: [String: [String]] = [:]

  static func load() -> CollapsedTags {
    let stored = UserDefaults(suiteName: appGroupId)?.dictionary(forKey: key) as? [String: [String]]
    return CollapsedTags(tagsByProject: stored ?? [:])
  }

  func save() {
    UserDefaults(suiteName: appGroupId)?.set(tagsByProject, forKey: Self.key)
  }

  func contains(_ tag: String, projectId: String) -> Bool { tagsByProject[projectId]?.contains(tag) ?? false }

  mutating func toggle(_ tag: String, projectId: String) {
    var tags = tagsByProject[projectId] ?? []
    if let index = tags.firstIndex(of: tag) {
      tags.remove(at: index)
    } else {
      tags.append(tag)
    }
    tagsByProject[projectId] = tags.isEmpty ? nil : tags
  }
}

/// Collapses or expands the group of a tag. Only concerns the widgets, so it runs in the extension without the app.
struct ToggleTagIntent: AppIntent {
  static var title: LocalizedStringResource = "Collapse or expand a tag"
  static var isDiscoverable = false

  @Parameter(title: "Project")
  var projectId: String

  @Parameter(title: "Tag")
  var tag: String

  init() {}

  init(projectId: String, tag: String) {
    self.projectId = projectId
    self.tag = tag
  }

  func perform() async throws -> some IntentResult {
    var collapsedTags = CollapsedTags.load()
    collapsedTags.toggle(tag, projectId: projectId)
    collapsedTags.save()
    // The system only reloads the widget that was tapped
    WidgetCenter.shared.reloadTimelines(ofKind: TasksWidget.kind)
    return .result()
  }
}

/// A line of the tasks widget
enum TaskRow: Identifiable {
  case header(tag: String, taskCount: Int, isCollapsed: Bool)
  /// A task is listed once for each of its tags
  case task(WidgetSnapshot.Task, tag: String?)

  var id: [String] {
    switch self {
    case .header(let tag, _, _): ["tag", tag]
    case .task(let task, let tag): ["task", task.id] + (tag.map { [$0] } ?? [])
    }
  }

  private var taskId: String? {
    if case .task(let task, _) = self { task.id } else { nil }
  }

  static func rows(for groups: [WidgetSnapshot.TaskGroup], isCollapsed: (String) -> Bool) -> [TaskRow] {
    groups.flatMap { group -> [TaskRow] in
      let tasks = group.tasks.map { TaskRow.task($0, tag: group.tag) }
      guard let tag = group.tag else { return tasks }
      let collapsed = isCollapsed(tag)
      return [.header(tag: tag, taskCount: tasks.count, isCollapsed: collapsed)] + (collapsed ? [] : tasks)
    }
  }

  /// The first [maxRows] of [rows], and how many tasks are only in the rows that do not fit
  static func fitting(_ rows: [TaskRow], maxRows: Int) -> (rows: [TaskRow], hiddenTasks: Int) {
    let visible = Array(rows.prefix(maxRows))
    let visibleTasks = Set(visible.compactMap(\.taskId))
    return (visible, Set(rows.compactMap(\.taskId)).subtracting(visibleTasks).count)
  }
}

struct TasksWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: SnapshotEntry

  private var maxRows: Int { family == .systemLarge ? 10 : 3 }

  var body: some View {
    if let snapshot = entry.snapshot, let state = entry.state(keepsChosenProject: true) {
      content(snapshot: snapshot, state: state)
    } else {
      OpenAppView()
    }
  }

  /// The medium widget has no space for the headers of the tags
  private func rows(snapshot: WidgetSnapshot, project: WidgetSnapshot.Project) -> [TaskRow] {
    guard family == .systemLarge else {
      return snapshot.visibleTasks(of: project, at: entry.date).map { .task($0, tag: nil) }
    }
    return TaskRow.rows(for: snapshot.taskGroups(of: project, at: entry.date)) {
      entry.collapsedTags.contains($0, projectId: project.id)
    }
  }

  @ViewBuilder
  private func content(snapshot: WidgetSnapshot, state: WidgetSnapshot.State) -> some View {
    let project = state.project
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        if let project {
          Circle().fill(project.swiftUIColor).frame(width: 10, height: 10)
        }
        Text(project?.name ?? snapshot.string("nothingActive")).font(.headline).lineLimit(1)
        if let project {
          Spacer(minLength: 0)
          if state.canToggle {
            recordingButton(snapshot: snapshot, state: state, project: project)
          }
          Link(destination: WidgetActions.addTask(projectId: project.id)) {
            Image(systemName: "plus")
              .font(.headline)
              .foregroundStyle(project.swiftUIColor)
              .frame(width: 32, height: 22, alignment: .trailing)
              .contentShape(Rectangle())
          }
          .accessibilityLabel(snapshot.string("addTask"))
        }
      }

      if let project {
        let (rows, hiddenTasks) = TaskRow.fitting(rows(snapshot: snapshot, project: project), maxRows: maxRows)
        if rows.isEmpty {
          Text(snapshot.string("noTasks"))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ForEach(rows) { row in
            switch row {
            case .header(let tag, let taskCount, let isCollapsed):
              tagHeader(tag, taskCount: taskCount, isCollapsed: isCollapsed, project: project)
            case .task(let task, _):
              taskButton(task, project: project)
            }
          }
          if hiddenTasks > 0 {
            Text("+\(hiddenTasks)").font(.footnote).foregroundStyle(.secondary)
          }
          Spacer(minLength: 0)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  /// Starts a recording for [project], or stops the running one
  private func recordingButton(
    snapshot: WidgetSnapshot, state: WidgetSnapshot.State, project: WidgetSnapshot.Project
  ) -> some View {
    ActionButton(url: WidgetActions.toggleRecording(projectId: project.id, isRecording: state.isRecording), runsInBackground: true) {
      Image(systemName: state.isRecording ? "stop.fill" : "play.fill")
        .font(.headline)
        .foregroundStyle(project.swiftUIColor)
        .frame(width: 32, height: 22, alignment: .trailing)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(snapshot.string(state.isRecording ? "stopRecording" : "startRecording"))
  }

  private func taskButton(_ task: WidgetSnapshot.Task, project: WidgetSnapshot.Project) -> some View {
    ActionButton(
      url: WidgetActions.toggleTask(taskId: task.id),
      runsInBackground: task.canEdit
    ) {
      HStack(spacing: 8) {
        Image(systemName: "square").foregroundStyle(project.swiftUIColor)
        Text(task.title).font(.subheadline).lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
    }
  }

  /// Shows the number of open tasks, as done tasks are not listed
  private func tagHeader(_ tag: String, taskCount: Int, isCollapsed: Bool, project: WidgetSnapshot.Project) -> some View {
    Button(intent: ToggleTagIntent(projectId: project.id, tag: tag)) {
      HStack(spacing: 8) {
        // As wide as the box of a task, so the texts are aligned
        Image(systemName: "square").hidden().overlay {
          Image(systemName: isCollapsed ? "chevron.right" : "chevron.down").font(.footnote.bold())
        }
        Text(tag).font(.subheadline.bold()).lineLimit(1)
        Spacer(minLength: 0)
        Text("\(taskCount)").font(.footnote)
      }
      .foregroundStyle(.secondary)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}
