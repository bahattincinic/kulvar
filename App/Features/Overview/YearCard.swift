import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// The distance of the year so far, over last year's.
struct YearCard: View {
    private let year: Period
    private let last: Period
    private let comparison: TrainingStats.Comparison
    private let current: [TrainingStats.CumulativePoint]
    private let previous: [TrainingStats.CumulativePoint]
    @Environment(\.fillsRow) private var fillsRow

    init(activities: [Activity], now: Date) {
        year = Period(.year, containing: now)
        last = year.shifted(by: -1)
        comparison = TrainingStats.compare(activities, year, with: last, now: now)
        current = TrainingStats.cumulative(activities, metric: .distance, in: year, now: now)
        previous = TrainingStats.cumulative(activities, metric: .distance, in: last, now: now)
    }

    var body: some View {
        Card {
            // An open iPhone Duo held upright has no room for both on one line.
            ViewThatFits(in: .horizontal) {
                CardHeader("Distance this year") { legends }
                VStack(alignment: .leading, spacing: 8) {
                    CardHeader("Distance this year")
                    legends
                }
            }
            Headline(
                figure: Format.kilometres(comparison.current.distance),
                sentence: Compared.sentence(comparison, metric: .distance, with: last), size: 32)
            chart
                .frame(minHeight: 170, idealHeight: 190, maxHeight: fillsRow ? .infinity : 200)
                .accessibilityHidden(true)
        }
        .accessibilityRegion("year-card")
    }

    private var chart: some View {
        Chart {
            ForEach(current) { point in
                AreaMark(x: .value("Day", point.day), y: .value("Total", point.value), series: .value("Period", "area"), stacking: .unstacked)
                    .foregroundStyle(
                        LinearGradient(colors: [Theme.brand.opacity(0.28), Theme.brand.opacity(0.02)], startPoint: .top, endPoint: .bottom))
            }
            ForEach(previous) { point in
                LineMark(x: .value("Day", point.day), y: .value("Total", point.value), series: .value("Period", "previous"))
                    .foregroundStyle(Theme.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            ForEach(current) { point in
                LineMark(x: .value("Day", point.day), y: .value("Total", point.value), series: .value("Period", "current"))
                    .foregroundStyle(Theme.brand)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let last = current.last {
                PointMark(x: .value("Day", last.day), y: .value("Total", last.value))
                    .foregroundStyle(Theme.brand)
                    .symbolSize(60)
            }
        }
        // Room at the end, so that the last day's point is not cut in half.
        .chartXScale(domain: 0...372)
        .chartXAxis {
            AxisMarks(values: months.map(\.day)) { mark in
                AxisValueLabel(anchor: .topLeading) {
                    if let month = months.first(where: { $0.day == mark.as(Int.self) }) { Text(month.name) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [4, 4])).foregroundStyle(Theme.line)
            }
        }
        .chartLegend(.hidden)
    }

    /// Every second month, by the day it begins on.
    private var months: [(day: Int, name: String)] {
        stride(from: 0, to: 12, by: 2).map { month in
            let calendar = Calendar.training
            let start = calendar.date(byAdding: .month, value: month, to: year.start)!
            return (
                calendar.dateComponents([.day], from: year.start, to: start).day!,
                start.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated))
            )
        }
    }

    private var legends: some View {
        HStack(spacing: 12) {
            legend(year.title, isDashed: false)
            legend(last.title, isDashed: true)
        }
        .font(.caption)
        .foregroundStyle(Theme.secondary)
        .fixedSize()
    }

    private func legend(_ title: String, isDashed: Bool) -> some View {
        HStack(spacing: 5) {
            if isDashed {
                HStack(spacing: 2) { ForEach(0..<3, id: \.self) { _ in Capsule().fill(Theme.secondary).frame(width: 4, height: 2) } }
            } else {
                Capsule().fill(Theme.brand).frame(width: 15, height: 2.5)
            }
            Text(verbatim: title)
        }
    }
}
