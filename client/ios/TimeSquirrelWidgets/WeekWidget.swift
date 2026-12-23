import SwiftUI
import WidgetKit

/// The current calendar week in two columns, with a list of the timeblocks for each day. Today and the active timeblock
/// are highlighted, timeblocks that are over are faded. Tapping a timeblock or a day opens the app with that day.
struct WeekWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "WeekWidget", intent: FilterProjectIntent.self, provider: FilterTimelineProvider()) { entry in
      WeekWidgetView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Week")
    .description("The timeblocks of the current week.")
    .supportedFamilies([.systemLarge])
    // The days have their own background, so they need less space around them
    .contentMarginsDisabled()
  }
}

struct WeekWidgetView: View {
  /// More never fit, so these do not have to be tried
  private static let maxTimeblocksPerDay = 14

  let entry: SnapshotEntry

  var body: some View {
    if let snapshot = entry.snapshot {
      // All projects if the chosen one was deleted
      let days = snapshot.week(projectId: snapshot.project(entry.chosenProjectId)?.id, at: entry.date)
      HStack(alignment: .top, spacing: 6) {
        // The weekend usually has less timeblocks, so the second column has one day more
        column(Array(days.prefix(3)), snapshot: snapshot)
        column(Array(days.dropFirst(3)), snapshot: snapshot)
      }
      .padding(10)
    } else {
      OpenAppView()
    }
  }

  /// With as many timeblocks per day as fit, as widgets can not scroll
  private func column(_ days: [WidgetSnapshot.AgendaDay], snapshot: WidgetSnapshot) -> some View {
    ViewThatFits(in: .vertical) {
      ForEach((1...Self.maxTimeblocksPerDay).reversed(), id: \.self) { maxTimeblocks in
        VStack(spacing: 6) {
          ForEach(days, id: \.date) { day in
            self.day(day, maxTimeblocks: maxTimeblocks, snapshot: snapshot)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }

  private func day(_ day: WidgetSnapshot.AgendaDay, maxTimeblocks: Int, snapshot: WidgetSnapshot) -> some View {
    let isToday = Calendar.current.isDate(day.date, inSameDayAs: entry.date)
    let hiddenTimeblocks = day.timeblocks.count - maxTimeblocks
    // Days without timeblocks are opened at 9:00
    let start = day.timeblocks.first?.start ?? Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day.date)!.timeIntervalSince1970 * 1000
    return VStack(alignment: .leading, spacing: 2) {
      Link(destination: WidgetActions.showTime(start)) {
        HStack {
          Text(snapshot.format(day.date, .dateTime.weekday(.abbreviated).day()))
            .foregroundStyle(isToday ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.secondary))
          Spacer(minLength: 0)
          if hiddenTimeblocks > 0 {
            Text("+\(hiddenTimeblocks)").foregroundStyle(.secondary)
          }
        }
        .font(.caption2.bold())
        .contentShape(Rectangle())
      }
      ForEach(Array(day.timeblocks.prefix(maxTimeblocks).enumerated()), id: \.offset) { _, timeblock in
        Link(destination: WidgetActions.showTime(timeblock.start)) {
          row(timeblock, project: snapshot.project(timeblock.project))
        }
      }
    }
    .lineLimit(1)
    .padding(.horizontal, 7)
    .padding(.vertical, 5)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(isToday ? AnyShapeStyle(Color.brand.opacity(0.16)) : AnyShapeStyle(.fill.quaternary), in: RoundedRectangle(cornerRadius: 10))
  }

  private func row(_ timeblock: WidgetSnapshot.Timeblock, project: WidgetSnapshot.Project?) -> some View {
    let color = project?.swiftUIColor ?? .brand
    return HStack(spacing: 4) {
      RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 3)
      Text(timeblock.startDate, style: .time).foregroundStyle(.secondary).monospacedDigit().layoutPriority(1)
      Text("\(Text(project?.name ?? "").bold()) \(timeblock.description ?? "")")
      Spacer(minLength: 0)
    }
    .font(.caption2)
    // The bar would take all the height that is left otherwise
    .fixedSize(horizontal: false, vertical: true)
    .background(timeblock.isActive(at: entry.date) ? color.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 3))
    .opacity(timeblock.endDate <= entry.date ? 0.5 : 1)
    .contentShape(Rectangle())
  }
}
