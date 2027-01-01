import Charts
import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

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
                .font(.figure(family.isMedium ? 30 : 24)).lineLimit(1).minimumScaleFactor(0.5)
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
