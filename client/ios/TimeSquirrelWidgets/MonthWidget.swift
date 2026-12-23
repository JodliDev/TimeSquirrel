import SwiftUI
import WidgetKit

/// The weeks of the current month. Each day has a bar in the color of the project for each of its first timeblocks, the
/// bars of timeblocks that are over are faded. Tapping a day opens the app with that day.
struct MonthWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "MonthWidget", intent: FilterProjectIntent.self, provider: FilterTimelineProvider()) { entry in
      MonthWidgetView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Month")
    .description("The timeblocks of the current month.")
    .supportedFamilies([.systemLarge])
  }
}

struct MonthWidgetView: View {
  /// More do not fit
  private static let maxBars = 4

  let entry: SnapshotEntry

  var body: some View {
    if let snapshot = entry.snapshot {
      // All projects if the chosen one was deleted
      let project = snapshot.project(entry.chosenProjectId)
      let weeks = snapshot.month(projectId: project?.id, at: entry.date)
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(snapshot.format(entry.date, .dateTime.month(.wide).year())).font(.headline)
          Spacer(minLength: 0)
          if let project {
            Circle().fill(project.swiftUIColor).frame(width: 8, height: 8)
            Text(project.name).font(.caption).foregroundStyle(.secondary)
          }
        }
        .lineLimit(1)
        HStack(spacing: 0) {
          ForEach(weeks[0], id: \.date) { day in
            Text(snapshot.format(day.date, .dateTime.weekday(.narrow)))
              .font(.caption2)
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity)
          }
        }
        VStack(spacing: 0) {
          ForEach(weeks, id: \.first!.date) { week in
            HStack(spacing: 0) {
              ForEach(week, id: \.date) { day in
                Link(destination: WidgetActions.showTime(day.openTime)) {
                  self.day(day, snapshot: snapshot)
                }
              }
            }
          }
        }
      }
    } else {
      OpenAppView()
    }
  }

  private func day(_ day: WidgetSnapshot.AgendaDay, snapshot: WidgetSnapshot) -> some View {
    let isToday = Calendar.current.isDate(day.date, inSameDayAs: entry.date)
    let isInMonth = Calendar.current.isDate(day.date, equalTo: entry.date, toGranularity: .month)
    return VStack(spacing: 2) {
      Text("\(Calendar.current.component(.day, from: day.date))")
        .font(.caption2.weight(isToday ? .bold : .regular))
        .foregroundStyle(isToday ? Color.brand : .primary)
      ForEach(Array(day.timeblocks.prefix(Self.maxBars).enumerated()), id: \.offset) { _, timeblock in
        RoundedRectangle(cornerRadius: 2)
          .fill(snapshot.project(timeblock.project)?.swiftUIColor ?? .brand)
          .frame(height: 4)
          .opacity(timeblock.endDate <= entry.date ? 0.5 : 1)
      }
    }
    .padding(.horizontal, 3)
    .padding(.top, 2)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(isToday ? Color.brand.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 8))
    .opacity(isInMonth ? 1 : 0.4)
    .contentShape(Rectangle())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(snapshot.format(day.date, .dateTime.day().month(.wide).year()))
  }
}
