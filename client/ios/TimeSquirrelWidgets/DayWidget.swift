import AppIntents
import SwiftUI
import WidgetKit

/// A timeline of today (and tomorrow, if the widget is wide enough), like the day view of the app. Widgets can not
/// scroll, so it shows a window of some hours that moves with the time. The buttons in the header move it for a while
/// (see [DayScroll]).
/// Tapping a timeblock or an hour opens the app at that time.
struct DayWidget: Widget {
  nonisolated static let kind = "DayWidget"

  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: Self.kind, intent: FilterProjectIntent.self, provider: DayTimelineProvider()) { entry in
      DayWidgetView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("Day")
    .description("A timeline of today, and of tomorrow if there is enough space.")
    .supportedFamilies([.systemMedium, .systemLarge])
  }
}

/// The first hour that was chosen with the buttons. Shared by all day widgets, as widgets have no id to store something
/// for only one of them. After [end], the widgets follow the time again.
struct DayScroll {
  private static let hourKey = "dayScrollHour"
  private static let endKey = "dayScrollEnd"
  private static let duration: TimeInterval = 5 * 60

  let firstHour: Int
  let end: Date

  static func load() -> DayScroll? {
    guard let defaults = UserDefaults(suiteName: appGroupId), let end = defaults.object(forKey: endKey) as? Date else {
      return nil
    }
    return DayScroll(firstHour: defaults.integer(forKey: hourKey), end: end)
  }

  static func save(firstHour: Int) {
    let defaults = UserDefaults(suiteName: appGroupId)
    defaults?.set(firstHour, forKey: hourKey)
    defaults?.set(Date().addingTimeInterval(duration), forKey: endKey)
  }
}

/// Shows other hours of the day. Only concerns the widgets, so it runs in the extension without the app.
struct ScrollDayIntent: AppIntent {
  static var title: LocalizedStringResource = "Show other hours"
  static var isDiscoverable = false

  @Parameter(title: "First hour")
  var firstHour: Int

  init() {}

  init(firstHour: Int) {
    self.firstHour = firstHour
  }

  func perform() async throws -> some IntentResult {
    DayScroll.save(firstHour: firstHour)
    WidgetCenter.shared.reloadTimelines(ofKind: DayWidget.kind)
    return .result()
  }
}

struct DayEntry: TimelineEntry {
  let date: Date
  let snapshot: WidgetSnapshot?
  let chosenProjectId: String?
  let scroll: DayScroll?
}

struct DayTimelineProvider: AppIntentTimelineProvider {
  /// How often the line of the current time moves, and for how long this is planned in advance
  private static let interval: TimeInterval = 15 * 60
  private static let plannedIntervals = 32

  func placeholder(in context: Context) -> DayEntry {
    DayEntry(date: Date(), snapshot: nil, chosenProjectId: nil, scroll: nil)
  }

  func snapshot(for configuration: FilterProjectIntent, in context: Context) async -> DayEntry {
    DayEntry(date: Date(), snapshot: WidgetSnapshot.load(), chosenProjectId: configuration.project?.id, scroll: nil)
  }

  func timeline(for configuration: FilterProjectIntent, in context: Context) async -> Timeline<DayEntry> {
    let now = Date()
    let snapshot = WidgetSnapshot.load()
    let scroll = DayScroll.load()
    // At full quarters of an hour, which includes midnight
    let lastInterval = (now.timeIntervalSince1970 / Self.interval).rounded(.down)
    var dates = (1...Self.plannedIntervals).map {
      Date(timeIntervalSince1970: (lastInterval + Double($0)) * Self.interval)
    }
    if let scroll, scroll.end > now {
      dates.append(scroll.end)
    }
    let entries = ([now] + dates.sorted()).map {
      DayEntry(date: $0, snapshot: snapshot, chosenProjectId: configuration.project?.id, scroll: scroll)
    }
    return Timeline(entries: entries, policy: .atEnd)
  }
}

/// A timeblock in the timeline of a day. Timeblocks that overlap are shown side by side in lanes.
struct PlacedTimeblock {
  let timeblock: WidgetSnapshot.Timeblock
  /// Hours since midnight
  let start: Double
  let end: Double
  let lane: Int
  var laneCount = 1

  /// [timeblocks] of one day, ordered by their start
  static func place(_ timeblocks: [WidgetSnapshot.Timeblock]) -> [PlacedTimeblock] {
    var clusters: [[PlacedTimeblock]] = []
    for timeblock in timeblocks {
      let start = hours(timeblock.startDate)
      if clusters.last?.allSatisfy({ $0.end <= start }) ?? true {
        clusters.append([])
      }
      let usedLanes = Set(clusters.last!.filter { $0.end > start }.map(\.lane))
      let lane = (0...).first { !usedLanes.contains($0) }!
      clusters[clusters.count - 1].append(
        PlacedTimeblock(timeblock: timeblock, start: start, end: hours(timeblock.endDate), lane: lane))
    }
    return clusters.flatMap { cluster in
      let laneCount = cluster.map(\.lane).max()! + 1
      return cluster.map { placed in
        var placed = placed
        placed.laneCount = laneCount
        return placed
      }
    }
  }

  static func hours(_ date: Date) -> Double {
    let time = Calendar.current.dateComponents([.hour, .minute], from: date)
    return Double(time.hour!) + Double(time.minute!) / 60
  }
}

struct DayWidgetView: View {
  private static let labelWidth: CGFloat = 42
  private static let dayNamesHeight: CGFloat = 16
  /// Two days are shown if each of them has at least this width
  private static let minDayWidth: CGFloat = 105

  @Environment(\.widgetFamily) private var family
  let entry: DayEntry

  private var visibleHours: Int { family == .systemLarge ? 9 : 3 }

  /// From the hour before now on, unless other hours were chosen
  private var firstHour: Int {
    if let scroll = entry.scroll, entry.date < scroll.end {
      return clamp(scroll.firstHour)
    }
    return clamp(Calendar.current.component(.hour, from: entry.date) - 1)
  }

  private func clamp(_ hour: Int) -> Int { min(max(hour, 0), 24 - visibleHours) }

  var body: some View {
    if let snapshot = entry.snapshot {
      // All projects if the chosen one was deleted
      let project = snapshot.project(entry.chosenProjectId)
      VStack(alignment: .leading, spacing: 6) {
        header(snapshot: snapshot, project: project)
        timeline(snapshot: snapshot, project: project)
      }
    } else {
      OpenAppView()
    }
  }

  private func header(snapshot: WidgetSnapshot, project: WidgetSnapshot.Project?) -> some View {
    HStack(spacing: 6) {
      Text(snapshot.format(entry.date, .dateTime.weekday(.wide).day().month(.abbreviated))).font(.headline)
      if let project {
        Circle().fill(project.swiftUIColor).frame(width: 8, height: 8)
        Text(project.name).font(.caption).foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
      // One hour stays visible
      scrollButton("chevron.up", to: clamp(firstHour - visibleHours + 1))
      scrollButton("chevron.down", to: clamp(firstHour + visibleHours - 1))
    }
    .lineLimit(1)
  }

  private func scrollButton(_ image: String, to hour: Int) -> some View {
    Button(intent: ScrollDayIntent(firstHour: hour)) {
      Image(systemName: image)
        .font(.subheadline.bold())
        .foregroundStyle(Color.brand)
        .frame(width: 32, height: 22)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .opacity(hour == firstHour ? 0.3 : 1)
    .accessibilityLabel(Text(date(ofHour: hour), style: .time))
  }

  private func date(ofHour hour: Int, on day: Date? = nil) -> Date {
    let day = day ?? entry.date
    return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
  }

  private func timeline(snapshot: WidgetSnapshot, project: WidgetSnapshot.Project?) -> some View {
    GeometryReader { geometry in
      let blocksWidth = geometry.size.width - Self.labelWidth
      let dayCount = blocksWidth >= 2 * Self.minDayWidth ? 2 : 1
      let days = (0..<dayCount).map { offset in
        snapshot.day(projectId: project?.id, at: Calendar.current.date(byAdding: .day, value: offset, to: entry.date)!)
      }
      let dayWidth = blocksWidth / CGFloat(dayCount)
      let namesHeight = dayCount > 1 ? Self.dayNamesHeight : 0
      let hourHeight = (geometry.size.height - namesHeight) / CGFloat(visibleHours)
      VStack(alignment: .leading, spacing: 0) {
        if dayCount > 1 {
          dayNames(days, dayWidth: dayWidth, snapshot: snapshot)
        }
        ZStack(alignment: .topLeading) {
          hours(days, dayWidth: dayWidth, hourHeight: hourHeight)
          ForEach(Array(days.enumerated()), id: \.offset) { index, day in
            let x = Self.labelWidth + CGFloat(index) * dayWidth
            if index > 0 {
              Rectangle().fill(.quaternary)
                .frame(width: 0.5, height: hourHeight * CGFloat(visibleHours))
                .offset(x: x - 1.5)
            }
            timeblocks(PlacedTimeblock.place(day.timeblocks), dayWidth: dayWidth, hourHeight: hourHeight, snapshot: snapshot)
              .offset(x: x)
          }
          // Only belongs to today
          let now = PlacedTimeblock.hours(entry.date) - Double(firstHour)
          if now >= 0 && now < Double(visibleHours) {
            Rectangle().fill(.red)
              .frame(width: dayWidth + (dayCount > 1 ? 4 : 6), height: 1.5)
              .offset(x: Self.labelWidth - 6, y: CGFloat(now) * hourHeight)
          }
        }
      }
    }
  }

  /// "Today" and "Tomorrow" above their timeblocks
  private func dayNames(_ days: [WidgetSnapshot.AgendaDay], dayWidth: CGFloat, snapshot: WidgetSnapshot) -> some View {
    HStack(spacing: 0) {
      ForEach(Array(days.enumerated()), id: \.offset) { index, day in
        Text(snapshot.dayName(Calendar.current.startOfDay(for: day.date), at: entry.date))
          .foregroundStyle(index == 0 ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.secondary))
          .frame(width: dayWidth, alignment: .leading)
      }
    }
    .font(.caption2.bold())
    .lineLimit(1)
    .minimumScaleFactor(0.7)
    .padding(.leading, Self.labelWidth)
    .frame(height: Self.dayNamesHeight, alignment: .top)
  }

  /// The lines and times of the visible hours. Each day opens the app at its own time
  private func hours(_ days: [WidgetSnapshot.AgendaDay], dayWidth: CGFloat, hourHeight: CGFloat) -> some View {
    VStack(spacing: 0) {
      ForEach(firstHour..<(firstHour + visibleHours), id: \.self) { hour in
        HStack(spacing: 0) {
          Link(destination: WidgetActions.showTime(date(ofHour: hour).timeIntervalSince1970 * 1000)) {
            Text(date(ofHour: hour), style: .time)
              .font(.caption2)
              .foregroundStyle(.secondary)
              .lineLimit(1)
              .minimumScaleFactor(0.7)
              .frame(width: Self.labelWidth - 4, alignment: .leading)
              .padding(.top, 1)
              .frame(width: Self.labelWidth + dayWidth, height: hourHeight, alignment: .topLeading)
              .contentShape(Rectangle())
          }
          ForEach(days.dropFirst(), id: \.date) { day in
            let time = date(ofHour: hour, on: day.date)
            Link(destination: WidgetActions.showTime(time.timeIntervalSince1970 * 1000)) {
              Color.clear.frame(width: dayWidth, height: hourHeight).contentShape(Rectangle())
            }
            .accessibilityLabel(Text(time, format: .dateTime.weekday(.wide).hour().minute()))
          }
        }
        .overlay(alignment: .top) { Rectangle().fill(.quaternary).frame(height: 0.5) }
      }
    }
  }

  /// The timeblocks of one day, only the parts within the visible hours
  private func timeblocks(
    _ timeblocks: [PlacedTimeblock], dayWidth: CGFloat, hourHeight: CGFloat, snapshot: WidgetSnapshot
  ) -> some View {
    ForEach(Array(timeblocks.enumerated()), id: \.offset) { _, placed in
      let start = max(placed.start, Double(firstHour))
      let end = min(placed.end, Double(firstHour + visibleHours))
      if start < end {
        let width = dayWidth / CGFloat(placed.laneCount)
        let height = CGFloat(end - start) * hourHeight
        Link(destination: WidgetActions.showTime(placed.timeblock.start)) {
          block(placed.timeblock, project: snapshot.project(placed.timeblock.project), height: height)
        }
        .frame(width: width - 2, height: height)
        .offset(x: CGFloat(placed.lane) * width, y: CGFloat(start - Double(firstHour)) * hourHeight)
      }
    }
  }

  private func block(_ timeblock: WidgetSnapshot.Timeblock, project: WidgetSnapshot.Project?, height: CGFloat) -> some View {
    let name = Text(project?.name ?? "").bold()
    let description = timeblock.description ?? ""
    return Group {
      if height >= 30 {
        VStack(alignment: .leading, spacing: 0) {
          name
          Text(description)
        }
      } else if height >= 12 {
        Text("\(name) \(description)")
      } else {
        Color.clear
      }
    }
    .font(.caption2)
    .lineLimit(1)
    .foregroundStyle(project?.isLight ?? false ? Color.black.opacity(0.87) : .white)
    .padding(.horizontal, 5)
    .padding(.vertical, height >= 18 ? 1.5 : 0)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(project?.swiftUIColor ?? .brand, in: RoundedRectangle(cornerRadius: 4))
    .contentShape(Rectangle())
  }
}
