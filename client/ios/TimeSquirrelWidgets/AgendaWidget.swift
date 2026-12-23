import AppIntents
import SwiftUI
import WidgetKit

/// The upcoming timeblocks grouped by day, days without timeblocks are left out. The active timeblock is highlighted.
/// Tapping a timeblock opens the app with its day. Widgets can not scroll, so only the next timeblocks that fit are shown.
struct AgendaWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "AgendaWidget", intent: FilterProjectIntent.self, provider: AgendaTimelineProvider()) { entry in
      AgendaWidgetView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Agenda")
    .description("The timeblocks of the coming days.")
    .supportedFamilies([.systemMedium, .systemLarge])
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

struct AgendaTimelineProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> SnapshotEntry { .placeholder }

  func snapshot(for configuration: FilterProjectIntent, in context: Context) async -> SnapshotEntry {
    .current(chosenProjectId: configuration.project?.id)
  }

  func timeline(for configuration: FilterProjectIntent, in context: Context) async -> Timeline<SnapshotEntry> {
    SnapshotEntry.timeline(chosenProjectId: configuration.project?.id)
  }
}

struct AgendaWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: SnapshotEntry

  /// More never fit, so these do not have to be tried
  private var maxTimeblocks: Int { family == .systemLarge ? 10 : 4 }

  var body: some View {
    if let snapshot = entry.snapshot {
      // All projects if the chosen one was deleted
      let projectId = snapshot.project(entry.chosenProjectId)?.id
      if snapshot.agenda(projectId: projectId, at: entry.date, maxTimeblocks: 1).isEmpty {
        Text(snapshot.string("noTimeblocks")).font(.subheadline).foregroundStyle(.secondary)
      } else {
        // As many timeblocks as fit, depending on the number of days they are on
        ViewThatFits(in: .vertical) {
          ForEach((1...maxTimeblocks).reversed(), id: \.self) { count in
            agenda(snapshot.agenda(projectId: projectId, at: entry.date, maxTimeblocks: count), snapshot: snapshot)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
    } else {
      OpenAppView()
    }
  }

  private func agenda(_ days: [WidgetSnapshot.AgendaDay], snapshot: WidgetSnapshot) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      ForEach(days, id: \.date) { day in
        VStack(alignment: .leading, spacing: 2) {
          Text(snapshot.dayName(day.date, at: entry.date))
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .lineLimit(1)
          ForEach(Array(day.timeblocks.enumerated()), id: \.offset) { _, timeblock in
            Link(destination: WidgetActions.showTime(timeblock.start)) {
              row(timeblock, project: snapshot.project(timeblock.project))
            }
          }
        }
      }
    }
  }

  private func row(_ timeblock: WidgetSnapshot.Timeblock, project: WidgetSnapshot.Project?) -> some View {
    let color = project?.swiftUIColor ?? .brand
    return HStack(spacing: 8) {
      VStack(alignment: .trailing, spacing: 0) {
        Text(timeblock.startDate, style: .time)
        Text(timeblock.endDate, style: .time).foregroundStyle(.secondary)
      }
      .font(.caption)
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .frame(width: 52, alignment: .trailing)
      RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4)
      VStack(alignment: .leading, spacing: 0) {
        Text(project?.name ?? "").font(.subheadline)
        if let description = timeblock.description {
          Text(description).font(.caption).foregroundStyle(.secondary)
        }
      }
      .lineLimit(1)
      Spacer(minLength: 0)
    }
    // The bar would take all the height that is left otherwise
    .fixedSize(horizontal: false, vertical: true)
    .padding(.vertical, 2)
    .background(timeblock.isActive(at: entry.date) ? color.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 6))
    .contentShape(Rectangle())
  }
}
