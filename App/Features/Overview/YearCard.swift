import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// The year so far in one figure, with last year as a shadow behind it.
struct YearCard: View {
    private let year: Period
    private let comparison: TrainingStats.Comparison
    private let current: [TrainingStats.CumulativePoint]
    private let previous: [TrainingStats.CumulativePoint]

    init(activities: [Activity], now: Date) {
        year = Period(.year, containing: now)
        let last = year.shifted(by: -1)
        comparison = TrainingStats.compare(activities, year, with: last, now: now)
        current = TrainingStats.cumulative(activities, metric: .distance, in: year, now: now)
        previous = TrainingStats.cumulative(activities, metric: .distance, in: last, now: now)
    }

    var body: some View {
        Card(LocalizedStringResource(stringLiteral: year.title)) {
            Headline(
                figure: Format.kilometres(comparison.current.distance),
                sentence: Compared.sentence(comparison, metric: .distance, with: year.shifted(by: -1)), size: 34)
            Chart {
                ForEach(previous) { point in
                    AreaMark(x: .value("Day", point.day), y: .value("Total", point.value), series: .value("Period", "previous"), stacking: .unstacked)
                        .foregroundStyle(Theme.secondary.opacity(0.18))
                }
                ForEach(current) { point in
                    LineMark(x: .value("Day", point.day), y: .value("Total", point.value), series: .value("Period", "current"))
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                if let last = current.last {
                    PointMark(x: .value("Day", last.day), y: .value("Total", last.value))
                        .foregroundStyle(Theme.accent)
                        .symbolSize(90)
                }
            }
            .chartXScale(domain: 0...370)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .frame(minHeight: 120, maxHeight: .infinity)
            .accessibilityHidden(true)
            HStack(spacing: 16) {
                StatTile(title: "Time", value: Format.hours(comparison.current.duration))
                StatTile(title: "Climb", value: Format.metres(comparison.current.elevation))
            }
        }
        .accessibilityRegion("year-card")
    }
}

/// Says in words how one period stands against another.
enum Compared {
    static func sentence(_ comparison: TrainingStats.Comparison, metric: Metric, with other: Period) -> String {
        let difference = comparison.current[metric] - comparison.previous[metric]
        let amount = metric.format(abs(difference))
        guard comparison.previous[metric] > 0 else { return String(localized: "Nothing to compare with in \(other.shortTitle)") }
        if amount == metric.format(0) { return String(localized: "Level with \(other.shortTitle)") }
        return difference > 0
            ? String(localized: "\(amount) ahead of \(other.shortTitle)")
            : String(localized: "\(amount) behind \(other.shortTitle)")
    }
}
