import Charts
import KulvarModel
import KulvarStats
import SwiftUI

typealias Volume = (periods: [Period], buckets: [TrainingStats.Bucket])

struct VolumeChartCard: View {
    var volume: Volume
    @Binding var metric: Metric
    var now: Date
    @State private var cursor: String?

    var body: some View {
        // The running period would drag the average down, so it is left out.
        let finished = volume.periods.filter { !$0.contains(now) }
        let totals = volume.buckets.filter { !$0.period.contains(now) }.reduce(into: Totals()) { $0.merge($1.totals) }
        let average = { (metric: Metric) in finished.isEmpty ? 0 : totals[metric] / Double(finished.count) }
        let sports = Sport.allCases.filter { sport in volume.buckets.contains { $0.sport == sport } }

        Card {
            Text(sentence).font(.system(.title3, weight: .semibold)).tracking(-0.3).accessibilityAddTraits(.isHeader)
            MetricTabs(selection: $metric) { $0.format(average($0)) }
            chart(average: average(metric))
                .frame(height: 320)
            if sports.count > 1 { SportLegend(sports: sports) }
        }
        .accessibilityRegion("volume-chart")
    }

    private var sentence: String {
        switch volume.periods.first?.granularity {
        case .year: String(localized: "An average year")
        case .month: String(localized: "An average month")
        default: String(localized: "An average week")
        }
    }

    private func chart(average: Double) -> some View {
        Chart {
            ForEach(volume.buckets) { bucket in
                BarMark(
                    x: .value("Period", key(bucket.period)),
                    y: .value("Amount", bucket.totals[metric] / metric.axisDivisor),
                    width: .ratio(0.72)
                )
                .foregroundStyle(Theme.color(bucket.sport))
                .opacity(cursor == nil || cursor == key(bucket.period) ? 1 : 0.45)
                .cornerRadius(3)
            }
            if average > 0 {
                RuleMark(y: .value("Average", average / metric.axisDivisor))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(Theme.secondary)
            }
            if let period = volume.periods.first(where: { key($0) == cursor }) {
                RuleMark(x: .value("Period", key(period)))
                    .foregroundStyle(.clear)
                    .annotation(
                        position: .top, spacing: 0,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                    ) { readout(period) }
            }
        }
        .chartXScale(domain: volume.periods.map(key))
        .chartXAxis {
            // The closure filters too: on a Mac, a text axis marks every value whatever `values` says.
            AxisMarks(values: labelled.map(key)) { value in
                if let period = labelled.first(where: { key($0) == value.as(String.self) }) {
                    AxisValueLabel { Text(period.shortTitle).fixedSize() }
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
        .chartLegend(.hidden)
        .chartCursor($cursor)
    }

    private var labelled: [Period] {
        let step = max(1, Int((Double(volume.periods.count) / 7).rounded(.up)))
        return volume.periods.enumerated().filter { $0.offset % step == 0 }.map(\.element)
    }

    private func key(_ period: Period) -> String { "\(Int(period.start.timeIntervalSince1970))" }

    private func readout(_ period: Period) -> some View {
        let buckets = volume.buckets.filter { $0.period == period }
        let total = buckets.reduce(0) { $0 + $1.totals[metric] }
        let rows = buckets.map {
            ChartReadout.Row(
                name: String(localized: $0.sport.title), value: metric.format($0.totals[metric]),
                color: Theme.color($0.sport))
        }
        return ChartReadout(
            title: period.title,
            rows: rows.count == 1
                ? rows : rows + [.init(name: String(localized: "Total"), value: metric.format(total))])
    }
}

struct SportLegend: View {
    var sports: [Sport]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(sports) { sport in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.color(sport)).frame(width: 10, height: 10)
                        Text(sport.title).font(.caption).foregroundStyle(Theme.secondary)
                    }
                }
            }
        }
    }
}

/// The same numbers as text, newest first. Each row opens what was done in that time.
struct VolumeTable: View {
    var volume: Volume
    var sport: Sport?
    var now: Date
    @Environment(AppRouter.self) private var router

    var body: some View {
        Card("By period") {
            VStack(spacing: 0) {
                line {
                    Text("Period")
                } cell: {
                    Text($0.title)
                } end: {
                    Color.clear.frame(height: 1)
                }
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                .padding(.bottom, 8)
                ForEach(volume.periods.reversed()) { period in
                    let totals = sum(period)
                    // Time without training is left out: a long list of zeros says nothing.
                    if totals[.count] > 0 {
                        Divider().overlay(Theme.line)
                        Button {
                            router.showActivities(ActivityFilter(sport: sport, dates: period.interval))
                        } label: {
                            line {
                                Text(period.shortTitle).foregroundStyle(period.contains(now) ? Theme.accent : Theme.text)
                            } cell: {
                                Text($0.format(totals[$0])).monospacedDigit()
                            } end: {
                                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.secondary)
                            }
                            .font(.callout)
                            .frame(minHeight: 42)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("volume-row")
                    }
                }
            }
        }
        .accessibilityRegion("volume-table")
    }

    private func line(
        @ViewBuilder name: () -> some View, @ViewBuilder cell: @escaping (Metric) -> some View, @ViewBuilder end: () -> some View
    ) -> some View {
        HStack(spacing: 10) {
            name().frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Metric.allCases) { cell($0).frame(maxWidth: .infinity, alignment: .trailing) }
            end().frame(width: 8)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func sum(_ period: Period) -> Totals {
        volume.buckets.filter { $0.period == period }.reduce(into: Totals()) { $0.merge($1.totals) }
    }
}
