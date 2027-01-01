import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// Fitness, fatigue and form over time, and what they mean today.
struct FormView: View {
    @Environment(SessionStore.self) private var sessions
    @Environment(TrainingStore.self) private var training
    @State private var range = Range.sixMonths
    @State private var result: Result?

    enum Range: Int, CaseIterable, Identifiable {
        case threeMonths = 91, sixMonths = 182, year = 365, all = 100_000
        var id: Int { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .threeMonths: "3 months"
            case .sixMonths: "6 months"
            case .year: "1 year"
            case .all: "All"
            }
        }
    }

    private struct Result {
        var days: [Fitness.Day]
        var estimated: Int
    }

    var body: some View {
        Page(title: "Form") {
            if training.activities.isEmpty {
                NoActivitiesView()
            } else if let result, let today = result.days.last {
                ControlRow {
                    Segments(selection: $range, options: Range.allCases, identifier: "form-range") { $0.title }
                }
                let days = Array(result.days.suffix(range.rawValue))
                Card {
                    Headline(figure: Format.signed(today.form), sentence: Fitness.state(today).sentence)
                    tiles(result.days, today)
                    LoadChart(days: thinned(days))
                }
                .accessibilityRegion("form-chart")
                explanation(result)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 320)
            }
        }
        .task(id: training.activities) {
            let activities = training.activities
            let result = await inBackground {
                let load = TrainingLoad(activities)
                return Result(
                    days: Fitness.days(activities, load: load, now: Calendar.trainingNow()), estimated: load.estimated.count)
            }
            // Not by whether the task was cancelled: changing tabs can do that to a page that stays.
            if activities == training.activities { self.result = result }
        }
        .accessibilityIdentifier("screen-form")
    }

    private func tiles(_ days: [Fitness.Day], _ today: Fitness.Day) -> some View {
        let weekAgo = days.dropLast(7).last ?? today
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), alignment: .topLeading)], alignment: .leading, spacing: 14) {
            StatTile(title: "Fitness", value: Format.whole(today.fitness))
            StatTile(title: "Fatigue", value: Format.whole(today.fatigue))
            StatTile(title: "Last 7 days", value: Format.signed(today.fitness - weekAgo.fitness))
        }
    }

    private func explanation(_ result: Result) -> some View {
        Card("How to read this") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Fitness is your training load averaged over six weeks, fatigue over one week. Form is the gap between them at the start of the day.")
                if sessions.source == .health {
                    Text("Apple Health has no training load, so it is estimated from heart rate zones, or from time when there is no heart rate.")
                } else if sessions.source == .polar {
                    Text("The training load is Polar's Cardio Load. Where there is none, it is estimated from heart rate zones, or from time.")
                } else if result.estimated > 0 {
                    Text(
                        "Garmin sent no training load for \(result.estimated) of \(training.activities.count) activities. Theirs is estimated from heart rate zones, or from time when there is no heart rate."
                    )
                    .accessibilityIdentifier("estimated-load")
                }
                Text("It counts training only, not sleep, stress or illness.")
            }
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
        }
    }

    /// Enough points for any screen, and always today's.
    private func thinned(_ days: [Fitness.Day]) -> [Fitness.Day] {
        let step = max(days.count / 400, 1)
        return days.reversed().enumerated().filter { $0.offset % step == 0 }.map(\.element).reversed()
    }
}

/// Two charts on one time axis: fitness with fatigue, and form below them.
private struct LoadChart: View {
    var days: [Fitness.Day]
    @State private var cursor: Date?

    var body: some View {
        let selected = cursor.flatMap { date in
            days.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                legend("Fitness", Theme.speed)
                legend("Fatigue", Theme.heart)
            }
            Chart {
                ForEach(days) { day in
                    LineMark(x: .value("Day", day.date), y: .value("Load", day.fatigue), series: .value("Series", "fatigue"))
                        .foregroundStyle(Theme.heart)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
                ForEach(days) { day in
                    LineMark(x: .value("Day", day.date), y: .value("Load", day.fitness), series: .value("Series", "fitness"))
                        .foregroundStyle(Theme.speed)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                if let selected {
                    RuleMark(x: .value("Day", selected.date))
                        .foregroundStyle(Theme.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .annotation(
                            position: .top, spacing: 0,
                            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                        ) { readout(selected) }
                }
            }
            .chartXAxis(.hidden)
            .modifier(LoadAxes(days: days))
            .chartCursor($cursor)
            .frame(height: 260)
            VStack(alignment: .leading, spacing: 8) {
                Text("Form").font(.headline)
                Chart {
                    ForEach(days) { day in
                        AreaMark(
                            x: .value("Day", day.date), yStart: .value("Zero", 0), yEnd: .value("Form", max(day.form, 0)),
                            series: .value("Series", "fresh")
                        )
                        .foregroundStyle(Theme.speed.opacity(0.75))
                        AreaMark(
                            x: .value("Day", day.date), yStart: .value("Zero", 0), yEnd: .value("Form", min(day.form, 0)),
                            series: .value("Series", "tired")
                        )
                        .foregroundStyle(Theme.heart.opacity(0.75))
                    }
                    RuleMark(y: .value("Zero", 0)).foregroundStyle(Theme.secondary).lineStyle(StrokeStyle(lineWidth: 1))
                    if let selected {
                        RuleMark(x: .value("Day", selected.date))
                            .foregroundStyle(Theme.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1))
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { mark in
                        AxisValueLabel {
                            if let date = mark.as(Date.self) { Text(date.formatted(axisStyle)) }
                        }
                    }
                }
                .modifier(LoadAxes(days: days))
                .chartCursor($cursor)
                .frame(height: 130)
                HStack(spacing: 16) {
                    legend("Rested", Theme.speed)
                    legend("Tired", Theme.heart)
                }
            }
        }
    }

    private var axisStyle: Date.FormatStyle {
        let style = Date.FormatStyle(timeZone: .gmt)
        let isLong = (days.last?.date ?? .now).timeIntervalSince(days.first?.date ?? .now) > 500 * 86_400
        return isLong ? style.month(.abbreviated).year(.twoDigits) : style.day().month(.abbreviated)
    }

    private func readout(_ day: Fitness.Day) -> some View {
        ChartReadout(
            title: Format.day(day.date),
            rows: [
                .init(name: String(localized: "Fitness"), value: Format.whole(day.fitness), color: Theme.speed),
                .init(name: String(localized: "Fatigue"), value: Format.whole(day.fatigue), color: Theme.heart),
                .init(name: String(localized: "Form"), value: Format.signed(day.form)),
                .init(name: String(localized: "Load that day"), value: Format.whole(day.load)),
            ])
    }

    private func legend(_ title: LocalizedStringResource, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 16, height: 3)
            Text(title).font(.caption).foregroundStyle(Theme.secondary)
        }
    }
}

/// The same width for both charts' labels, so their days line up.
private struct LoadAxes: ViewModifier {
    var days: [Fitness.Day]

    func body(content: Content) -> some View {
        content
            .chartXScale(domain: (days.first?.date ?? .now)...(days.last?.date ?? .now))
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { mark in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel {
                        if let number = mark.as(Double.self) {
                            Text(Format.whole(number)).monospacedDigit().frame(width: 34, alignment: .leading)
                        }
                    }
                }
            }
    }
}
