import SwiftUI
import WidgetKit

/// The tasks of the project, like the task list below the recording controls of the home screen.
/// Shows the same project as the recording widget. Tapping a task marks it as done or not done.
struct TasksWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "TasksWidget", intent: SelectProjectIntent.self, provider: SnapshotTimelineProvider()) { entry in
      TasksWidgetView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Tasks")
    .description("The tasks of the current project.")
    .supportedFamilies([.systemMedium, .systemLarge])
  }
}

struct TasksWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: SnapshotEntry

  private var maxTasks: Int { family == .systemLarge ? 10 : 3 }

  var body: some View {
    if let snapshot = entry.snapshot, let state = entry.state {
      content(snapshot: snapshot, project: state.project)
        .widgetURL(WidgetActions.open(projectId: state.project?.id))
    } else {
      OpenAppView()
    }
  }

  @ViewBuilder
  private func content(snapshot: WidgetSnapshot, project: WidgetSnapshot.Project?) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        if let project {
          Circle().fill(project.swiftUIColor).frame(width: 10, height: 10)
        }
        Text(project?.name ?? snapshot.string("nothingActive")).font(.headline).lineLimit(1)
      }

      if let project {
        let tasks = snapshot.visibleTasks(of: project, at: entry.date)
        if tasks.isEmpty {
          Text(snapshot.string("noTasks"))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ForEach(tasks.prefix(maxTasks)) { task in
            ActionButton(
              url: WidgetActions.toggleTask(taskId: task.id),
              runsInBackground: task.canEdit,
              openUrl: WidgetActions.open(projectId: project.id)
            ) {
              HStack(spacing: 8) {
                Image(systemName: task.done ? "checkmark.square.fill" : "square")
                  .foregroundStyle(project.swiftUIColor)
                Text(task.title)
                  .font(.subheadline)
                  .foregroundStyle(task.done ? .secondary : .primary)
                  .lineLimit(1)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          if tasks.count > maxTasks {
            Text("+\(tasks.count - maxTasks)").font(.footnote).foregroundStyle(.secondary)
          }
          Spacer(minLength: 0)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}
