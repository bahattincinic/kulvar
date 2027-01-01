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
        WatchLatestWidget()
        WatchRhythmWidget()
        WatchRecoveryWidget()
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

struct WatchLatestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "latest", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "latest") { LatestComplication(digest: $0) }
        }
        .configurationDisplayName("Last session")
        .description("Your last session at a glance.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

struct WatchRhythmWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "rhythm", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "rhythm") { RhythmComplication(digest: $0, now: entry.now) }
        }
        .configurationDisplayName("Consistency")
        .description("How many weeks in a row you have trained.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct WatchRecoveryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "recovery", provider: DigestProvider()) { entry in
            WidgetFrame(entry: entry, screen: "recovery") { RecoveryComplication(readings: $0.recovery(now: entry.now)) }
        }
        .configurationDisplayName(LocalizedStringResource.recovery)
        .description("Sleep, heart rate variability and resting heart rate, once turned on on the iPhone.")
        .supportedFamilies([.accessoryRectangular])
    }
}

private struct LatestComplication: View {
    var digest: TrainingDigest
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let activity = digest.latest {
            let main = activity.distance > 0 ? Format.distance(activity) : Format.hours(activity.duration)
            if family == .accessoryInline {
                Label {
                    Text(verbatim: main)
                } icon: {
                    Image(systemName: activity.sport.symbol)
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Image(systemName: activity.sport.symbol)
                        Text(activity.sport.title)
                        Spacer(minLength: 2)
                        Text(activity.localStart.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.abbreviated)))
                    }
                    .font(.caption2.weight(.semibold))
                    Text(verbatim: main).font(.title3.weight(.bold)).widgetAccentable()
                    if activity.distance > 0 { Text(verbatim: Format.hours(activity.duration)).font(.caption2) }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct RhythmComplication: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let rhythm = digest.rhythm(now: now)
        switch family {
        case .accessoryInline: Text("\(rhythm.streak) weeks in a row")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                Text("\(rhythm.streak) weeks in a row").font(.headline).widgetAccentable().lineLimit(1).minimumScaleFactor(0.7)
                WeekColumns(weeks: rhythm.weeks)
            }
        case .accessoryCorner:
            Text(verbatim: "\(rhythm.streak)").font(.title2.weight(.bold)).widgetCurvesContent().widgetLabel { Text("weeks in a row") }
        default:
            VStack(spacing: -1) {
                Image(systemName: "repeat").font(.caption2.weight(.bold))
                Text(verbatim: "\(rhythm.streak)").font(.title3.weight(.bold)).minimumScaleFactor(0.6).widgetAccentable()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { AccessoryWidgetBackground().clipShape(.circle) }
            .accessibilityElement()
            .accessibilityLabel("\(rhythm.streak) weeks in a row")
        }
    }
}

private struct RecoveryComplication: View {
    var readings: [TrainingDigest.Reading]

    var body: some View {
        if readings.isEmpty {
            Text("Turn on Recovery on your iPhone.").font(.caption2)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(readings.prefix(3)) { reading in
                    HStack(spacing: 6) {
                        Image(systemName: reading.measure.symbol).font(.system(size: 11, weight: .semibold)).frame(width: 15)
                        Text(verbatim: reading.measure.format(reading.value)).font(.footnote.weight(.semibold)).widgetAccentable()
                        Spacer(minLength: 2)
                        if let standing = reading.standing, standing != .usual {
                            Image(systemName: standing == .above ? "arrow.up" : "arrow.down").font(.system(size: 10, weight: .bold))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(reading.measure.title))
                    .accessibilityValue(Text(verbatim: reading.measure.format(reading.value)))
                }
            }
        }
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
