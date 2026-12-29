import Charts
import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

/// What all widgets share: the dark surface, the screen a tap opens, and what to show before there is any data.
struct WidgetFrame<Content: View>: View {
    var entry: DigestEntry
    var screen: String
    @ViewBuilder var content: (TrainingDigest) -> Content
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let digest = entry.digest, !digest.activities.isEmpty {
                content(digest)
            } else if family.isOnLockScreen {
                Image(systemName: "figure.run")
            } else {
                Text("Open Kulvar to connect it to Garmin.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .foregroundStyle(Theme.text)
        .widgetURL(URL(string: "\(WidgetFile.scheme)://\(screen)"))
        .containerBackground(for: .widget) {
            if !family.isOnLockScreen { WidgetBackground(light: entry.digest.flatMap(light) ?? Theme.accent) }
        }
        // The colours are made for this background, whatever the system is set to.
        .environment(\.colorScheme, .dark)
    }

    private func light(_ digest: TrainingDigest) -> Color? {
        WeekSummary(activities: digest.activities, now: entry.now).leader.map(Theme.color)
    }
}

/// Lit by the sport that leads the week, like the app's first card.
struct WidgetBackground: View {
    var light: Color

    var body: some View {
        Theme.card.overlay(
            RadialGradient(
                colors: [light.opacity(0.34), light.opacity(0.08), .clear], center: .topTrailing, startRadius: 0,
                endRadius: 260))
    }
}

struct WeekWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let summary = WeekSummary(activities: digest.activities, now: now)
        let isWide = family == .systemMedium
        // Time leads, so when lanes have to go it is the shortest ones.
        let lanes = Array(
            summary.lanes.sorted { $0.longest > $1.longest }.prefix(isWide ? 5 : 3))
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 18)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                WidgetTitle("This week")
                Text(Format.hours(summary.comparison.current.duration))
                    .font(.figure(isWide ? 30 : 26)).lineLimit(1).minimumScaleFactor(0.5)
                if isWide {
                    Text(summary.sentence)
                        .font(.caption).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Age(digest: digest, now: now)
            }
            .frame(width: isWide ? 124 : nil, alignment: .leading)
            if !isWide { Spacer(minLength: 0) }
            VStack(spacing: isWide ? 9 : 7) {
                let scale = max((lanes.map(\.longest).max() ?? 0) * 1.05, 1)
                ForEach(lanes) { lane in
                    HStack(spacing: 7) {
                        Image(systemName: lane.sport.symbol).font(.system(size: 11, weight: .semibold)).frame(width: 15)
                        LaneBar(
                            share: lane.comparison.current.duration / scale, mark: lane.comparison.previous.duration / scale,
                            color: Theme.color(lane.sport))
                        if isWide {
                            Text(Format.hours(lane.comparison.current.duration))
                                .font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                                .frame(width: 58, alignment: .trailing)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(lane.sport.title))
                    .accessibilityValue(Text(verbatim: Format.hours(lane.comparison.current.duration)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: isWide ? .infinity : nil)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

extension WeekSummary.Lane {
    fileprivate var longest: Double { max(comparison.current.duration, comparison.previous.duration) }
}

struct FormWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let day = digest.form(now: now) {
            let state = Fitness.state(day)
            switch family {
            #if os(iOS)
                case .accessoryInline: Text("Form \(Format.signed(day.form)), \(state.advice)")
                case .accessoryCircular:
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: -1) {
                            Text(Format.signed(day.form)).font(.figure(19)).minimumScaleFactor(0.5).widgetAccentable()
                            Text("Form").font(.system(size: 11, weight: .medium))
                        }
                        .padding(4)
                    }
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Form").font(.headline)
                        Text(Format.signed(day.form)).font(.figure(20)).widgetAccentable()
                        Text(state.advice).font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
            #endif
            default:
                VStack(alignment: .leading, spacing: 2) {
                    WidgetTitle("Form")
                    Text(Format.signed(day.form)).font(.figure(40)).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                    Text(state.advice)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Age(digest: digest, now: now)
                    Spacer(minLength: 0)
                    HStack(spacing: 12) {
                        level("Fitness", day.fitness, Theme.speed)
                        level("Fatigue", day.fatigue, Theme.heart)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private func level(_ title: LocalizedStringKey, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: 5) {
                Capsule().fill(color).frame(width: 3, height: 12).widgetAccentable()
                Text(Format.whole(value)).font(.subheadline.weight(.bold)).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct RaceWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let race = digest.races.upcoming(now: now).first {
            let days = race.daysLeft(now: now)
            switch family {
            #if os(iOS)
                case .accessoryInline: Text("\(race.title), \(race.countdown(now: now))")
                case .accessoryCircular:
                    ZStack {
                        AccessoryWidgetBackground()
                        VStack(spacing: 0) {
                            Image(systemName: "flag.checkered").font(.system(size: 11, weight: .semibold))
                            Text(Format.whole(Double(days))).font(.figure(19)).minimumScaleFactor(0.5).widgetAccentable()
                        }
                        .padding(4)
                    }
                    .accessibilityElement()
                    .accessibilityLabel(Text("\(race.title), \(race.countdown(now: now))"))
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 0) {
                        Text(race.title).font(.headline).lineLimit(1)
                        Text(race.countdown(now: now)).font(.figure(20)).minimumScaleFactor(0.6).widgetAccentable()
                        Text(Format.dayWithoutYear(race.day)).font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
            #endif
            default:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: race.sport.symbol).foregroundStyle(Theme.color(race.sport)).widgetAccentable()
                        Text("Next race").foregroundStyle(Theme.secondary)
                    }
                    .font(.caption.weight(.semibold))
                    Text(days > 1 ? Format.whole(Double(days)) : race.countdown(now: now))
                        .font(.figure(days > 1 ? 44 : 26)).lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
                    if days > 1 { Text("days to go").font(.caption).foregroundStyle(Theme.secondary) }
                    Spacer(minLength: 0)
                    Text(race.title).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
                    Text(Format.dayWithoutYear(race.day)).font(.caption).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else if family.isOnLockScreen {
            Image(systemName: "flag.checkered")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                WidgetTitle("Next race")
                Text("Add a race in Kulvar and it shows up here.").font(.subheadline).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct GoalsWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let goal = digest.goals.first {
            let progress = progress(goal)
            switch family {
            #if os(iOS)
                case .accessoryCircular:
                    Gauge(value: min(progress.share, 1)) {
                        Image(systemName: goal.sport?.symbol ?? "flag.fill")
                    } currentValueLabel: {
                        Text(Format.portion(progress.share)).minimumScaleFactor(0.5)
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .widgetAccentable()
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 3) {
                        Text(goal.sportTitle).font(.headline)
                        Text("\(goal.metric.format(progress.done)) of \(goal.metric.format(goal.target))")
                            .font(.subheadline).lineLimit(1).minimumScaleFactor(0.7)
                        ProgressView(value: min(progress.share, 1)).widgetAccentable()
                    }
            #endif
            case .systemMedium:
                VStack(alignment: .leading, spacing: 0) {
                    WidgetTitle("Goals")
                    Spacer(minLength: 4)
                    VStack(spacing: 9) {
                        ForEach(digest.goals.prefix(3)) { row($0) }
                    }
                    Spacer(minLength: 0)
                    Age(digest: digest, now: now)
                }
            default:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: goal.sport?.symbol ?? "flag.fill")
                        Text(goal.granularity.title)
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                    Text(Format.portion(progress.share)).font(.figure(34)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(goal.metric.format(progress.done)) of \(goal.metric.format(goal.target))")
                        .font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Age(digest: digest, now: now)
                    Spacer(minLength: 0)
                    bar(goal, progress)
                    Text(goal.sentence(progress))
                        .font(.caption2).foregroundStyle(Theme.secondary).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else if family.isOnLockScreen {
            Image(systemName: "flag.fill")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                WidgetTitle("Goals")
                Text("Set a goal in Kulvar and it shows up here.").font(.subheadline).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func progress(_ goal: Goal) -> GoalProgress { GoalProgress(goal, activities: digest.activities, now: now) }

    private func bar(_ goal: Goal, _ progress: GoalProgress) -> some View {
        LaneBar(
            share: progress.share, mark: progress.isReached ? nil : progress.expected / max(goal.target, 1), color: goal.color)
    }

    private func row(_ goal: Goal) -> some View {
        let progress = progress(goal)
        return VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: goal.sport?.symbol ?? "flag.fill").font(.system(size: 11, weight: .semibold)).frame(width: 15)
                Text("\(goal.metric.format(progress.done)) of \(goal.metric.format(goal.target))").fontWeight(.semibold)
                Text(goal.granularity.title).foregroundStyle(Theme.secondary)
                Spacer(minLength: 4)
                Text(Format.portion(progress.share)).fontWeight(.bold).monospacedDigit()
            }
            .font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            bar(goal, progress)
        }
        .accessibilityElement(children: .combine)
    }
}

struct YearWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let year = Period(.year, containing: now)
        let last = year.shifted(by: -1)
        let comparison = TrainingStats.compare(digest.activities, year, with: last, now: now)
        VStack(alignment: .leading, spacing: 2) {
            WidgetTitle(verbatim: year.title)
            Text(Format.kilometres(comparison.current.distance))
                .font(.figure(family == .systemMedium ? 30 : 24)).lineLimit(1).minimumScaleFactor(0.5)
            Text(Compared.sentence(comparison, metric: .distance, with: last))
                .font(.caption).foregroundStyle(Theme.secondary).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Age(digest: digest, now: now)
            chart(
                TrainingStats.cumulative(digest.activities, metric: .distance, in: year, now: now),
                TrainingStats.cumulative(digest.activities, metric: .distance, in: last, now: now))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func chart(_ current: [TrainingStats.CumulativePoint], _ previous: [TrainingStats.CumulativePoint]) -> some View {
        Chart {
            ForEach(previous.filter { $0.day % 5 == 0 }) { point in
                AreaMark(x: .value("Day", point.day), y: .value("Total", point.value), series: .value("Period", "previous"), stacking: .unstacked)
                    .foregroundStyle(Theme.secondary.opacity(0.22))
            }
            ForEach(current.filter { $0.day % 5 == 0 || $0.day == current.count - 1 }) { point in
                LineMark(x: .value("Day", point.day), y: .value("Total", point.value), series: .value("Period", "current"))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .chartXScale(domain: 0...366)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .widgetAccentable()
        .accessibilityHidden(true)
    }
}

/// One lane: how far, with a mark for last week or an even pace.
private struct LaneBar: View {
    var share: Double
    var mark: Double?
    var color: Color

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.text.opacity(0.12)).frame(height: 8)
                if share > 0 { Capsule().fill(color).frame(width: max(min(share, 1) * width, 8), height: 8).widgetAccentable() }
                if let mark, mark > 0 {
                    Capsule().fill(Theme.text).frame(width: 2.5, height: 14).offset(x: min(mark, 1) * width - 1.25)
                }
            }
            .frame(height: 14)
        }
        .frame(height: 14)
    }
}

private struct WidgetTitle: View {
    private var text: Text

    init(_ key: LocalizedStringKey) { text = Text(key) }
    init(verbatim: String) { text = Text(verbatim: verbatim) }

    var body: some View { text.font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary) }
}

/// Says how old the numbers are, once they are too old to pass for today's.
private struct Age: View {
    var digest: TrainingDigest
    var now: Date

    var body: some View {
        if let updated = digest.updated.map({ Calendar.trainingNow($0) }), now.timeIntervalSince(updated) > 2 * 86_400 {
            Text("As of \(updated.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated)))")
                .font(.caption2.weight(.semibold))
        }
    }
}

extension WidgetFamily {
    fileprivate var isOnLockScreen: Bool {
        #if os(iOS)
            [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(self)
        #else
            false
        #endif
    }
}
