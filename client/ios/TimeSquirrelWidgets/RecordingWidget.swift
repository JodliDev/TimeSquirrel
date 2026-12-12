import SwiftUI
import WidgetKit

/// The play / stop button with the project, description and payment, like the recording controls of the home screen.
/// The small widget only shows the button. Tapping the details opens the app to change them.
struct RecordingWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "RecordingWidget", intent: SelectProjectIntent.self, provider: SnapshotTimelineProvider()) { entry in
      RecordingWidgetView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Recording")
    .description("Start and stop recordings.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct RecordingWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: SnapshotEntry

  var body: some View {
    if let snapshot = entry.snapshot, let state = entry.state {
      content(snapshot: snapshot, state: state)
        .widgetURL(WidgetActions.open(projectId: state.project?.id))
    } else {
      OpenAppView()
    }
  }

  @ViewBuilder
  private func content(snapshot: WidgetSnapshot, state: WidgetSnapshot.State) -> some View {
    let color = state.project?.swiftUIColor ?? .brand
    let projectName = state.project?.name ?? snapshot.string("selectProject")

    if family == .systemSmall {
      VStack(spacing: 4) {
        button(snapshot: snapshot, state: state, color: color)
        if let recording = state.recording {
          duration(since: recording.startDate, color: color)
        } else {
          Text(projectName).font(.footnote).lineLimit(1)
        }
      }
    } else {
      HStack(spacing: 12) {
        VStack(spacing: 4) {
          button(snapshot: snapshot, state: state, color: color)
          if let recording = state.recording {
            duration(since: recording.startDate, color: color)
          }
        }
        .frame(width: 100)

        Link(destination: WidgetActions.open(projectId: state.project?.id)) {
          VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
              if state.project != nil {
                Circle().fill(color).frame(width: 10, height: 10)
              }
              Text(projectName).font(.headline).lineLimit(1)
            }
            if let description = state.description, !description.isEmpty {
              Text(description).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            if let payment = state.payment {
              Text(payment).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
      }
    }
  }

  private func button(snapshot: WidgetSnapshot, state: WidgetSnapshot.State, color: Color) -> some View {
    ActionButton(
      url: WidgetActions.toggleRecording(projectId: state.project?.id),
      runsInBackground: state.canToggle,
      openUrl: WidgetActions.open(projectId: state.project?.id)
    ) {
      Image(systemName: state.isRecording ? "stop.fill" : "play.fill")
        .font(.system(size: 36))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(color, in: RoundedRectangle(cornerRadius: 16))
    }
    .accessibilityLabel(snapshot.string(state.isRecording ? "stopRecording" : "startRecording"))
  }

  /// Counts up by itself, without new timeline entries
  private func duration(since start: Date, color: Color) -> some View {
    Text(start, style: .timer)
      .font(.system(size: 15, weight: .bold).monospacedDigit())
      .multilineTextAlignment(.center)
      .foregroundStyle(.white)
      .frame(maxWidth: .infinity, minHeight: 26)
      .background(color, in: RoundedRectangle(cornerRadius: 12))
  }
}
