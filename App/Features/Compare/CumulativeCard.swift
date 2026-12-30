import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// Two running totals from day one. The steeper line is the busier stretch.
struct CumulativeCard: View {
    @Binding private var metric: Metric
    private let current: Period
    private let previous: Period
    private let currentPoints: [TrainingStats.CumulativePoint]
    private let comparison: TrainingStats.Comparison
    private let previousPoints: [TrainingStats.CumulativePoint]
    @State private var cursor: Int?

    init(activities: [Activity], metric: Binding<Metric>, current: Period, previous: Period, now: Date) {
        _metric = metric
        let metric = metric.wrappedValue
        self.current = current
        self.previous = previous
        comparison = TrainingStats.compare(activities, current, with: previous, now: now)
        currentPoints = TrainingStats.cumulative(activities, metric: metric, in: current, now: now)
        previousPoints = TrainingStats.cumulative(activities, metric: metric, in: previous, now: now)
    }

    private var currentColor: Color { Theme.brand }
    private var previousColor: Color { Theme.secondary }

    var body: some View {
        Card {
            MetricTabs(selection: $metric) { $0.format(comparison.current[$0]) }
            Text(Compared.sentence(comparison, metric: metric, with: previous))
                .font(.callout).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            chart.frame(height: 320)
            HStack(spacing: 16) {
                legend(current.title, currentColor)
                legend(previous.title, previousColor)
            }
        }
        .accessibilityRegion("compare-chart")
    }

    private var chart: some View {
        Chart {
            line(previousPoints, name: "previous", color: previousColor)
            line(currentPoints, name: "current", color: currentColor)
            if let last = currentPoints.last {
                PointMark(x: .value("Day", last.day), y: .value("Total", last.value / metric.axisDivisor))
                    .symbolSize(70)
                    .foregroundStyle(currentColor)
            }
            if let day = clampedCursor {
                RuleMark(x: .value("Day", day))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(Theme.secondary)
                    .annotation(
                        position: .top, spacing: 0,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                    ) { readout(day) }
            }
        }
        .chartXScale(domain: 0...max(dayCount - 1, 1))
        .chartXAxis {
            AxisMarks(values: ticks) { value in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel(anchor: .topLeading) {
                    if let day = value.as(Int.self) { Text(tickLabel(day)) }
                }
            }
        }
        .chartYAxis {
            AxisMarks { _ in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel()
            }
        }
        .chartYAxisLabel { Text(metric.axisUnit) }
        .chartCursor($cursor)
    }

    private func line(_ points: [TrainingStats.CumulativePoint], name: String, color: Color) -> some ChartContent {
        ForEach(points) { point in
            LineMark(
                x: .value("Day", point.day), y: .value("Total", point.value / metric.axisDivisor),
                series: .value("Period", name)
            )
            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .foregroundStyle(color)
        }
    }

    private var dayCount: Int {
        [current, previous].map { Int($0.interval.duration / 86_400) }.max() ?? 1
    }

    private var clampedCursor: Int? { cursor.map { min(max($0, 0), dayCount - 1) } }

    private var ticks: [Int] {
        switch current.granularity {
        case .week: Array(0..<7)
        case .month: Array(stride(from: 0, to: dayCount, by: 7))
        case .year:
            stride(from: 0, to: 12, by: 2).map { month in
                let calendar = Calendar.training
                let start = calendar.date(byAdding: .month, value: month, to: current.start)!
                return calendar.dateComponents([.day], from: current.start, to: start).day!
            }
        }
    }

    private func tickLabel(_ day: Int) -> String {
        let date = Calendar.training.date(byAdding: .day, value: day, to: current.start)!
        let style = Date.FormatStyle(timeZone: .gmt)
        switch current.granularity {
        case .week: return date.formatted(style.weekday(.abbreviated))
        case .month: return "\(day + 1)"
        case .year: return date.formatted(style.month(.abbreviated))
        }
    }

    private func readout(_ day: Int) -> some View {
        let rows = [(current, currentPoints, currentColor), (previous, previousPoints, previousColor)]
            .compactMap { period, points, color in
                points.indices.contains(day)
                    ? ChartReadout.Row(name: period.shortTitle, value: metric.format(points[day].value), color: color)
                    : nil
            }
        return ChartReadout(title: String(localized: "Day \(day + 1)"), rows: rows)
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 16, height: 3)
            Text(title).font(.caption).foregroundStyle(Theme.secondary)
        }
    }
}
