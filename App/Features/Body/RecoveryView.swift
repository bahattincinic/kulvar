import AuthenticationServices
import Charts
import KulvarModel
import KulvarPolar
import KulvarStats
import SwiftUI

/// Sleep, heart rate variability, resting heart rate and steps next to the training, against the person's own usual.
struct RecoveryView: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(TrainingStore.self) private var training
    @Environment(PersonalDataStore.self) private var personal
    @Environment(BodyCoordinator.self) private var coordinator
    @Environment(\.isWideLayout) private var isWide
    @State private var range = Range.month
    @State private var load: [Fitness.Day] = []

    enum Range: Int, CaseIterable, Identifiable {
        case month = 30, threeMonths = 91, year = 364
        var id: Int { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .month: "30 days"
            case .threeMonths: "3 months"
            case .year: "1 year"
            }
        }
    }

    var body: some View {
        let now = Calendar.trainingNow()
        let recovery = Recovery(personal.body.days, now: now)
        let measures = recovery.measures
        Page(title: .recovery) {
            BodyProblem()
            if measures.isEmpty {
                NoRecovery(isReading: personal.body.isReading)
            } else {
                if let finding = recovery.finding(load: load) {
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(finding.title).font(.title3.weight(.semibold))
                            Text(finding.sentence).font(.callout).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .accessibilityRegion("recovery-finding")
                }
                ControlRow {
                    Segments(selection: $range, options: Range.allCases, identifier: "recovery-range") { $0.title }
                }
                LazyVGrid(columns: Array(repeating: GridItem(spacing: Theme.spacing, alignment: .top), count: isWide ? 2 : 1), spacing: Theme.spacing) {
                    ForEach(measures) { MeasureCard(measure: $0, recovery: recovery, count: range.rawValue) }
                    if !load.isEmpty { LoadCard(load: load, count: range.rawValue) }
                }
                explanation(measures)
            }
        }
        .task(id: training.activities) {
            let activities = training.activities
            let load = await inBackground { Fitness.days(activities, load: TrainingLoad(activities), now: Calendar.trainingNow()) }
            if !Task.isCancelled { self.load = load }
        }
        .accessibilityIdentifier("screen-recovery")
    }

    private func explanation(_ measures: [RecoveryMeasure]) -> some View {
        Card("How to read this") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your usual is the average of the four weeks before a day. Kulvar makes no score of it: how you feel counts as much as these numbers.")
                if !measures.contains(.sleep) {
                    Text("There is no sleep in the last four weeks. A watch only measures it when it is worn at night.")
                        .accessibilityIdentifier("no-sleep")
                }
                if sessions.source == .polar, !coordinator.measuresFromHealth.contains(.restingHeartRate) { Text("Polar does not say what your resting heart rate was on a day.") }
                Text("This is no medical advice.")
            }
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
        }
    }
}

private struct NoRecovery: View {
    var isReading: Bool

    var body: some View {
        if isReading {
            VStack(spacing: 14) {
                ProgressView()
                Text("Reading your days").foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 320)
        } else {
            ContentUnavailableView {
                Label("Nothing measured in the last four weeks", systemImage: "moon.zzz")
            } description: {
                Text("Sleep, heart rate variability, resting heart rate and steps appear here once your watch has measured them.")
            }
            .frame(maxWidth: .infinity, minHeight: 320)
        }
    }
}

/// Says why recovery or weight could not be read, and offers what helps.
struct BodyProblem: View {
    @Environment(PersonalDataStore.self) private var personal
    @Environment(BodyCoordinator.self) private var measures

    var body: some View {
        ForEach(personal.body.problems, id: \.self) { problem in
            Card {
                switch problem {
                case .needsPermission:
                    Text("Polar has not allowed this yet. Kulvar asked only for your training when you connected it.")
                    PolarPermissionButton()
                case .failed(let failure, let place):
                    Text(failure.message(for: place)).foregroundStyle(Theme.secondary)
                    Button("Try again") { measures.refresh() }.buttonStyle(.bordered)
                }
            }
            .accessibilityRegion("body-problem")
        }
    }
}

struct PolarPermissionButton: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(\.webAuthenticationSession) private var webAuthentication
    @State private var isAsking = false
    @State private var hasFailed = false

    var body: some View {
        Button("Allow at Polar") {
            isAsking = true
            Task {
                do {
                    try await sessions.allowMoreOfPolar { page in
                        try await webAuthentication.authenticate(using: page, callbackURLScheme: PolarSignIn.callbackScheme)
                    }
                } catch { hasFailed = true }
                isAsking = false
            }
        }
        .buttonStyle(.bordered)
        .disabled(isAsking)
        .accessibilityIdentifier("allow-polar")
        .alert("Polar did not allow it", isPresented: $hasFailed) {
        } message: {
            Text("Nothing has changed. Your training is still read as before.")
        }
    }
}

/// Every day as a quiet dot, and the week's average as the line to follow.
private struct MeasureCard: View {
    var measure: RecoveryMeasure
    var recovery: Recovery
    var count: Int
    @State private var cursor: Date?

    var body: some View {
        let points = recovery.points(measure, last: count)
        let trend = recovery.trend(measure, last: count)
        let latest = recovery.latest(measure)
        Card {
            CardHeader(measure.title, symbol: measure.symbol, color: measure.color)
            if let latest {
                Headline(figure: measure.format(latest.value), sentence: "\(Format.dayWithoutYear(latest.day)) · \(latest.comparison(measure))", size: 30)
            } else if let last = points.last {
                Headline(figure: measure.format(last.value), sentence: Format.dayWithoutYear(last.day), size: 30)
            }
            chart(points, trend)
            if measure == .sleep, let night = recovery.days.last(where: { $0.sleep != nil }), let deep = night.deepSleep, let rem = night.remSleep {
                HStack(spacing: 14) {
                    phase("Deep sleep", deep)
                    phase("Light sleep", night.lightSleep ?? 0)
                    phase("REM sleep", rem)
                }
            }
        }
        .accessibilityRegion("recovery-\(measure.rawValue)")
    }

    private func phase(_ title: LocalizedStringResource, _ seconds: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Theme.secondary)
            Text(Format.hours(seconds)).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func chart(_ points: [Recovery.Point], _ trend: [Recovery.Point]) -> some View {
        let selected = cursor.flatMap { date in points.min { abs($0.day.timeIntervalSince(date)) < abs($1.day.timeIntervalSince(date)) } }
        return Chart {
            ForEach(points) { point in
                PointMark(x: .value("Day", point.day), y: .value("Value", point.value / measure.axisDivisor))
                    .foregroundStyle(measure.color.opacity(0.35))
                    .symbolSize(count > 100 ? 9 : 22)
            }
            ForEach(trend) { point in
                LineMark(x: .value("Day", point.day), y: .value("Value", point.value / measure.axisDivisor))
                    .foregroundStyle(measure.color)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let selected {
                RuleMark(x: .value("Day", selected.day))
                    .foregroundStyle(Theme.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        readout(selected, trend.last { $0.day <= selected.day })
                    }
            }
        }
        .modifier(DayAxes(count: count, hours: measure == .sleep))
        .chartCursor($cursor)
        .frame(height: 170)
    }

    private func readout(_ point: Recovery.Point, _ week: Recovery.Point?) -> some View {
        ChartReadout(
            title: Format.day(point.day),
            rows: [.init(name: String(localized: "That day"), value: measure.format(point.value))]
                + (week.map { [.init(name: String(localized: "7-day average"), value: measure.format($0.value), color: measure.color)] } ?? []))
    }
}

/// The training on the same days, to look at beside the rest.
private struct LoadCard: View {
    var load: [Fitness.Day]
    var count: Int

    var body: some View {
        let days = load.suffix(count)
        // A year of single days is a comb. Weeks show the same.
        let bars = count > 100 ? weeks(Array(days)) : days.map { Recovery.Point(day: $0.date, value: $0.load) }
        Card {
            CardHeader("Training load", symbol: "bolt.fill")
            Headline(
                figure: Format.whole(load.suffix(7).reduce(0) { $0 + $1.load }), sentence: String(localized: "In the last 7 days"), size: 30)
            Chart(bars) { bar in
                BarMark(x: .value("Day", bar.day, unit: count > 100 ? .weekOfYear : .day, calendar: .training), y: .value("Load", bar.value))
                    .foregroundStyle(Theme.brand)
            }
            .modifier(DayAxes(count: count, startsAtZero: true))
            .frame(height: 170)
        }
        .accessibilityRegion("recovery-load")
    }

    private func weeks(_ days: [Fitness.Day]) -> [Recovery.Point] {
        Dictionary(grouping: days) { Period(.week, containing: $0.date).start }
            .map { Recovery.Point(day: $0.key, value: $0.value.reduce(0) { $0 + $1.load }) }.sorted { $0.day < $1.day }
    }
}

/// The same days across every chart of a page, so they can be read against each other.
struct DayAxes: ViewModifier {
    var count: Int
    var hours = false
    /// Bars lie about their size when they start anywhere else.
    var startsAtZero = false

    func body(content: Content) -> some View {
        let today = Calendar.training.startOfDay(for: Calendar.trainingNow())
        content
            .chartXScale(domain: today.addingTimeInterval(-Double(count - 1) * 86_400 - 43_200)...today.addingTimeInterval(86_400))
            .chartYScale(domain: .automatic(includesZero: startsAtZero))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { mark in
                    AxisValueLabel { if let date = mark.as(Date.self) { Text(date.formatted(style)).fixedSize() } }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { mark in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel {
                        if let number = mark.as(Double.self) {
                            Text(hours ? String(localized: "\(Format.compact(number)) h", comment: "Hours on an axis") : Format.compact(number)).monospacedDigit()
                                .frame(width: 42, alignment: .leading)
                        }
                    }
                }
            }
    }

    private var style: Date.FormatStyle {
        let style = Date.FormatStyle(timeZone: .gmt)
        return count > 300 ? style.month(.abbreviated).year(.twoDigits) : style.day().month(.abbreviated)
    }
}

/// The overview's short version: what was measured last, and how it compares.
struct RecoveryCard: View {
    @Environment(AppRouter.self) private var router
    @Environment(PersonalDataStore.self) private var personal

    var body: some View {
        let recovery = Recovery(personal.body.days, now: Calendar.trainingNow())
        let readings = recovery.measures.compactMap { measure in recovery.latest(measure).map { (measure: measure, reading: $0) } }
        Button { router.screen = .recovery } label: {
            Card(.recovery) {
                if readings.isEmpty {
                    if personal.body.isReading {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                    } else {
                        Text(personal.body.problems.isEmpty ? "Nothing measured in the last days." : "Could not be read. Open it to see why.")
                            .foregroundStyle(Theme.secondary)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(readings, id: \.measure) { measure, reading in
                        row(measure, reading)
                        if measure != readings.last?.measure { Divider().overlay(Theme.line) }
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recovery-card")
    }

    private func row(_ measure: RecoveryMeasure, _ reading: Recovery.Reading) -> some View {
        HStack(spacing: 14) {
            IconCircle(symbol: measure.symbol, color: measure.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(measure.title).fontWeight(.medium)
                Text(reading.comparison(measure)).font(.caption).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 8)
            if let standing = reading.standing, standing != .usual {
                Image(systemName: standing == .above ? "arrow.up" : "arrow.down").font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.secondary).accessibilityHidden(true)
            }
            FigureText(measure.format(reading.value), size: 20)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .monospacedDigit()
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
