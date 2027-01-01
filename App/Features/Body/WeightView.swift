import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// Weight as the average of a week, the way to the goal, and every single entry.
struct WeightView: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @State private var range = Range.threeMonths
    @State private var edited: WeightEntry?
    @State private var editsGoal = false
    @State private var thresholdPower: Double?
    @State private var showsAll = false

    enum Range: Int, CaseIterable, Identifiable {
        case threeMonths = 91, year = 364, all = 731
        var id: Int { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .threeMonths: "3 months"
            case .year: "1 year"
            case .all: "2 years"
            }
        }
    }

    var body: some View {
        let now = Calendar.trainingNow()
        let trend = personal.body.trend
        Page(title: .bodyWeight) {
            BodyProblem()
            if let current = trend.current {
                Card {
                    WeightHeadline(now: now)
                    if let goal = personal.body.goal, let progress = trend.progress(goal, now: now) { WeightBar(progress: progress) }
                    tiles(trend, current, now: now)
                }
                .accessibilityRegion("weight-summary")
                ControlRow { Segments(selection: $range, options: Range.allCases, identifier: "weight-range") { $0.title } }
                Card { WeightChart(trend: trend, goal: personal.body.goal, count: range.rawValue) }
                entries(trend)
            } else {
                ContentUnavailableView {
                    Label("No weight yet", systemImage: "scalemass")
                } description: {
                    Text(emptyText)
                }
                .frame(minHeight: 280)
            }
            Card("How to read this") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("From one day to the next, weight changes mostly with water. The line is the average of 7 days, and that is what Kulvar compares with your goal.")
                    Text("What you enter here stays on this device and does not go to Garmin or Polar. To take it to another device, use the export in the settings.")
                }
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
            }
        } controls: {
            Button {
                editsGoal = true
            } label: {
                Label("Goal", systemImage: "target")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("weight-goal")
            AddButton(title: "Add weight", identifier: "add-weight") { edited = .new(trend: trend, now: now) }
        }
        .sheet(item: $edited) { WeightEditor(entry: $0) }
        .sheet(isPresented: $editsGoal) { WeightGoalEditor(goal: personal.body.goal, current: trend.current) }
        .task { thresholdPower = if let ftp = personal.workouts.athlete.ftp { ftp } else { await training.suggestedFTP() } }
        .modifier(InlineTitle())
        .accessibilityIdentifier("screen-weight")
    }

    private var emptyText: LocalizedStringResource {
        switch sessions.source {
        case .garmin: "Enter what you weigh, or let your scale send it to Garmin Connect. Kulvar reads it from there."
        case .polar: "Enter what you weigh here or in Polar Flow. Kulvar reads it from there."
        case .health: "Enter what you weigh, or turn Apple Health on for weight in the settings."
        }
    }

    private func tiles(_ trend: WeightTrend, _ current: Double, now: Date) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), alignment: .topLeading)], alignment: .leading, spacing: 14) {
            if let latest = trend.latest { StatTile(title: "Last weighed", value: Format.bodyWeight(latest.kilograms)) }
            if let pace = trend.pace(now: now) { StatTile(title: "Per week", value: Format.weightChange(pace)) }
            // Only means something to people who ride with a power meter.
            if let thresholdPower { StatTile(title: "Threshold power", value: "\((thresholdPower / current).formatted(.number.precision(.fractionLength(2)))) W/kg") }
        }
    }

    private func entries(_ trend: WeightTrend) -> some View {
        let own = Set(personal.body.ownWeights.map(\.day))
        let newestFirst = Array(trend.weights.reversed())
        let shown = showsAll ? newestFirst : Array(newestFirst.prefix(7))
        return Card("Entries") {
            VStack(spacing: 0) {
                ForEach(shown) { weight in
                    if own.contains(weight.day) {
                        Button {
                            edited = WeightEntry(former: weight.day, day: weight.day, kilograms: weight.kilograms)
                        } label: {
                            row(weight, isOwn: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("weight-entry")
                    } else {
                        row(weight, isOwn: false)
                    }
                    if weight.id != shown.last?.id { Divider().overlay(Theme.line) }
                }
            }
            if newestFirst.count > shown.count {
                Button("Show all \(newestFirst.count)") { showsAll = true }.buttonStyle(.borderless)
            }
        }
        .accessibilityRegion("weight-entries")
    }

    private func row(_ weight: BodyWeight, isOwn: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(Format.day(weight.day))
                Text(isOwn ? "Entered here" : "Read from a source").font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 8)
            FigureText(Format.bodyWeight(weight.kilograms), size: 18)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary).opacity(isOwn ? 1 : 0)
        }
        .padding(.vertical, 9)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension Format {
    /// "−0.4 kg".
    static func weightChange(_ kilograms: Double) -> String {
        "\(kilograms.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))) kg"
    }
}

/// Where the weight is, and what is left.
private struct WeightHeadline: View {
    var now: Date
    var size: CGFloat = 44
    @Environment(PersonalDataStore.self) private var personal

    var body: some View {
        if let current = personal.body.trend.current {
            Headline(figure: Format.bodyWeight(current), sentence: sentence, size: size)
        }
    }

    private var sentence: String {
        guard let goal = personal.body.goal, let progress = personal.body.trend.progress(goal, now: now) else {
            return String(localized: "Average of the last 7 days with an entry")
        }
        let target = Format.bodyWeight(goal.target)
        if progress.isReached { return String(localized: "You reached your goal of \(target).") }
        let left = String(localized: "\(Format.bodyWeight(progress.left)) to go to \(target)")
        guard let arrival = progress.arrival else { return left }
        return left + " · " + String(localized: "at this pace around \(Format.shortDay(arrival))")
    }
}

/// How far the way is done, with a mark where an even pace would be.
private struct WeightBar: View {
    var progress: WeightTrend.Progress

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.groove).frame(height: 7)
                Capsule().fill(Theme.power).frame(width: max(progress.share * width, 7), height: 7)
                if !progress.isReached, let expected = progress.expected {
                    Capsule().fill(Theme.text).frame(width: 3, height: 15).offset(x: expected * width - 1.5)
                }
            }
            .frame(height: 20)
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(Format.portion(progress.share))
    }
}

/// Weight in the plan: one glance, one tap to all of it, and one to enter today's.
struct WeightLane: View {
    var now: Date
    @Environment(PersonalDataStore.self) private var personal
    @State private var edited: WeightEntry?

    var body: some View {
        let trend = personal.body.trend
        HStack(alignment: .top, spacing: 12) {
            NavigationLink(value: PlanPage.weight) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(.bodyWeight).font(.subheadline).foregroundStyle(Theme.secondary)
                    if trend.current != nil {
                        WeightHeadline(now: now, size: 26)
                        if let goal = personal.body.goal, let progress = trend.progress(goal, now: now) { WeightBar(progress: progress) }
                    } else {
                        Text("No weight yet").fontWeight(.medium)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("weight-lane")
            Button {
                edited = .new(trend: trend, now: now)
            } label: {
                Label("Add weight", systemImage: "plus").labelStyle(.iconOnly).foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44).background(Theme.accent.opacity(0.13), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("quick-weight")
        }
        .sheet(item: $edited) { WeightEditor(entry: $0) }
    }
}

/// Single weights as dots, the week's average as the line, and the goal as a dashed one.
private struct WeightChart: View {
    var trend: WeightTrend
    var goal: WeightGoal?
    var count: Int
    @State private var cursor: Date?

    var body: some View {
        let first = Calendar.trainingNow().addingTimeInterval(-Double(count) * 86_400)
        let weights = trend.weights.filter { $0.day >= first }
        let means = trend.means.filter { $0.day >= first }
        let selected = cursor.flatMap { date in weights.min { abs($0.day.timeIntervalSince(date)) < abs($1.day.timeIntervalSince(date)) } }
        Chart {
            if let goal {
                RuleMark(y: .value("Goal", goal.target))
                    .foregroundStyle(Theme.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        Text("Goal \(Format.bodyWeight(goal.target))").font(.caption).foregroundStyle(Theme.secondary)
                    }
            }
            ForEach(weights) { weight in
                PointMark(x: .value("Day", weight.day), y: .value("Weight", weight.kilograms))
                    .foregroundStyle(Theme.power.opacity(0.35))
                    .symbolSize(22)
            }
            ForEach(means) { mean in
                LineMark(x: .value("Day", mean.day), y: .value("Weight", mean.kilograms))
                    .foregroundStyle(Theme.power)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let selected {
                RuleMark(x: .value("Day", selected.day))
                    .foregroundStyle(Theme.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        ChartReadout(
                            title: Format.day(selected.day),
                            rows: [.init(name: String(localized: "That day"), value: Format.bodyWeight(selected.kilograms))]
                                + (means.first { $0.day == selected.day }.map {
                                    [.init(name: String(localized: "7-day average"), value: Format.bodyWeight($0.kilograms), color: Theme.power)]
                                } ?? []))
                    }
            }
        }
        .modifier(DayAxes(count: count))
        .chartCursor($cursor)
        .frame(height: 230)
        .accessibilityRegion("weight-chart")
    }
}
