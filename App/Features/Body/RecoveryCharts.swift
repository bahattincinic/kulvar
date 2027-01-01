import AuthenticationServices
import Charts
import KulvarModel
import KulvarPolar
import KulvarStats
import SwiftUI

/// Every day as a quiet dot, and the week's average as the line to follow.
struct MeasureCard: View {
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
struct LoadCard: View {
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
