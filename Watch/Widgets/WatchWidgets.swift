import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

/// Complications for the watch face and the Smart Stack.
@main
struct WatchWidgets: WidgetBundle {
    init() {
        if let language = WidgetFile.read()?.language, Bundle.main.preferredLocalizations.first != language {
            UserDefaults.standard.set([language], forKey: "AppleLanguages")
        }
    }

    var body: some Widget {
        WatchWeekWidget()
        WatchFormWidget()
        WatchRaceWidget()
        WatchGoalsWidget()
    }
}

struct WatchWeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "overview") { WeekComplication(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("This week")
        .description("Every sport in its lane, against the same days of last week.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

struct WatchFormWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "form", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "form") { FormWidgetView(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("Form")
        .description("Whether to go hard or rest today.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct WatchRaceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "race", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "plan?race") { RaceWidgetView(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("Next race")
        .description("The days left until your next race.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct WatchGoalsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "goals", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "plan") { GoalsWidgetView(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("Goals")
        .description("How far you are, and whether you are on pace.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

private struct WeekComplication: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let summary = WeekSummary(activities: digest.activities, now: now)
        let time = Format.hours(summary.comparison.current.duration)
        if family == .accessoryInline {
            Text("This week: \(time)")
        } else {
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Text("This week").font(.headline)
                    Spacer(minLength: 4)
                    Text(time).font(.headline).widgetAccentable()
                }
                let lanes = summary.lanes.sorted { $0.comparison.current.duration > $1.comparison.current.duration }.prefix(2)
                let longest = lanes.map { max($0.comparison.current.duration, $0.comparison.previous.duration) }.max() ?? 0
                ForEach(lanes) { lane in
                    HStack(spacing: 6) {
                        Image(systemName: lane.sport.symbol).font(.system(size: 11, weight: .semibold)).frame(width: 15)
                        LaneBar(
                            share: lane.comparison.current.duration / max(longest, 1),
                            mark: lane.comparison.previous.duration / max(longest, 1), color: Theme.color(lane.sport))
                    }
                }
            }
        }
    }
}
