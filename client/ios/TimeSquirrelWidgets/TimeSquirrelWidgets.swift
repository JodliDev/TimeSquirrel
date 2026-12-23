import SwiftUI
import WidgetKit

@main
struct TimeSquirrelWidgets: WidgetBundle {
  var body: some Widget {
    RecordingWidget()
    TasksWidget()
    AgendaWidget()
    DayWidget()
    WeekWidget()
    MonthWidget()
  }
}

/// A button that runs [url] in the background (see BackgroundIntent), or does nothing if [runsInBackground] is false
struct ActionButton<Label: View>: View {
  let url: URL
  let runsInBackground: Bool
  @ViewBuilder let label: () -> Label

  var body: some View {
    if runsInBackground {
      Button(intent: BackgroundIntent(url: url, appGroup: appGroupId), label: label).buttonStyle(.plain)
    } else {
      // Without the permission (or a project) the button does nothing
      label()
    }
  }
}

/// Shown until the app ran once
struct OpenAppView: View {
  var body: some View {
    VStack(spacing: 8) {
      Image(systemName: "play.fill")
        .font(.title)
        .foregroundStyle(.white)
        .frame(width: 56, height: 56)
        .background(Color.brand, in: RoundedRectangle(cornerRadius: 14))
      Text("Open TimeSquirrel").font(.footnote).multilineTextAlignment(.center)
    }
  }
}
