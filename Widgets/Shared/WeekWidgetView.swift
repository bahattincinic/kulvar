import Charts
import KulvarModel
import KulvarStats
import SwiftUI
import WidgetKit

struct WeekWidgetView: View {
    var digest: TrainingDigest
    var now: Date
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let summary = WeekSummary(activities: digest.activities, now: now)
        let isWide = family.isMedium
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
