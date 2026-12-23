import AppIntents
import WidgetKit

/// A project of the snapshot, to choose the project of a widget
struct ProjectEntity: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Project"
  static var defaultQuery = ProjectQuery()

  let id: String
  let name: String

  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ProjectQuery: EntityQuery {
  private var projects: [ProjectEntity] {
    (WidgetSnapshot.load()?.projects ?? []).map { ProjectEntity(id: $0.id, name: $0.name) }
  }

  func entities(for identifiers: [ProjectEntity.ID]) async throws -> [ProjectEntity] {
    projects.filter { identifiers.contains($0.id) }
  }

  func suggestedEntities() async throws -> [ProjectEntity] { projects }
}

/// The settings of a widget: the project it shows. Without one, it shows the project of the running recording or of
/// the current timeblock. The recording widget always shows a running recording, like the recording controls of the app.
struct SelectProjectIntent: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "Project"
  static var description = IntentDescription(
    "Without a project, the widget shows the project of the running recording or of the current timeblock.")

  @Parameter(title: "Project")
  var project: ProjectEntity?

  init() {}

  init(project: ProjectEntity?) {
    self.project = project
  }
}

/// A moment at which the widgets show [state]
struct SnapshotEntry: TimelineEntry {
  let date: Date
  let snapshot: WidgetSnapshot?
  let chosenProjectId: String?
  let collapsedTags: CollapsedTags

  func state(keepsChosenProject: Bool = false) -> WidgetSnapshot.State? {
    snapshot?.state(chosenProjectId: chosenProjectId, keepsChosenProject: keepsChosenProject, at: date)
  }

  static let placeholder = SnapshotEntry(date: Date(), snapshot: nil, chosenProjectId: nil, collapsedTags: CollapsedTags())

  /// What a widget with [chosenProjectId] shows now
  static func current(chosenProjectId: String?) -> SnapshotEntry {
    SnapshotEntry(
      date: Date(), snapshot: WidgetSnapshot.load(), chosenProjectId: chosenProjectId, collapsedTags: CollapsedTags.load())
  }

  /// One entry for now and one for every time a timeblock starts or ends, as the widgets can not update themselves
  static func timeline(chosenProjectId: String?) -> Timeline<SnapshotEntry> {
    let current = current(chosenProjectId: chosenProjectId)
    let changes = current.snapshot?.changeDates(after: current.date).prefix(50) ?? []
    let entries = [current] + changes.map {
      SnapshotEntry(
        date: $0, snapshot: current.snapshot, chosenProjectId: chosenProjectId, collapsedTags: current.collapsedTags)
    }
    return Timeline(entries: entries, policy: .atEnd)
  }
}

struct SnapshotTimelineProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> SnapshotEntry { .placeholder }

  func snapshot(for configuration: SelectProjectIntent, in context: Context) async -> SnapshotEntry {
    .current(chosenProjectId: configuration.project?.id)
  }

  func timeline(for configuration: SelectProjectIntent, in context: Context) async -> Timeline<SnapshotEntry> {
    SnapshotEntry.timeline(chosenProjectId: configuration.project?.id)
  }
}

/// The settings of a widget that shows all projects, or only the chosen one
struct FilterProjectIntent: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "Project"
  static var description = IntentDescription("Without a project, the widget shows the timeblocks of all projects.")

  @Parameter(title: "Project")
  var project: ProjectEntity?

  init() {}
}

struct FilterTimelineProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> SnapshotEntry { .placeholder }

  func snapshot(for configuration: FilterProjectIntent, in context: Context) async -> SnapshotEntry {
    .current(chosenProjectId: configuration.project?.id)
  }

  func timeline(for configuration: FilterProjectIntent, in context: Context) async -> Timeline<SnapshotEntry> {
    SnapshotEntry.timeline(chosenProjectId: configuration.project?.id)
  }
}
