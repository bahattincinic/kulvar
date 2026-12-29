import KulvarModel
import KulvarStats
import SwiftUI

/// This week against the same days of last week: a headline, then every sport in its own lane.
struct WeekCard: View {
    private let week: Period
    private let comparison: TrainingStats.Comparison
    private let lanes: [Lane]

    struct Lane: Identifiable {
        var sport: Sport
        var comparison: TrainingStats.Comparison
        var id: Sport { sport }
    }

    init(activities: [Activity], now: Date) {
        let week = Period(.week, containing: now)
        let last = week.shifted(by: -1)
        let recent = activities.filter { $0.localStart >= last.start }
        self.week = week
        comparison = TrainingStats.compare(recent, week, with: last, now: now)
        lanes = Sport.allCases.compactMap { sport in
            let comparison = TrainingStats.compare(
                recent.filter { $0.sport == sport }, week, with: last, now: now)
            return comparison.current.count + comparison.previous.count > 0
                ? Lane(sport: sport, comparison: comparison) : nil
        }
    }

    var body: some View {
        Card("This week", subtitle: week.title) {
            VStack(alignment: .leading, spacing: 22) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .bottom, spacing: 32) {
                        headline
                        tiles.frame(minWidth: 380)
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        headline
                        tiles
                    }
                }
                if !lanes.isEmpty { lanesView }
            }
        }
        .accessibilityIdentifier("week-card")
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Format.hours(comparison.current.duration)).font(.figure(46)).fixedSize()
            if let change = comparison.change(.duration) {
                HStack(spacing: 6) {
                    ChangeLabel(change: change)
                    Text("vs the same days last week").font(.subheadline).foregroundStyle(Theme.secondary)
                }
            }
        }
    }

    private var tiles: some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach([Metric.distance, .elevation, .count]) { metric in
                StatTile(
                    title: metric.title, value: metric.format(comparison.current[metric]),
                    change: comparison.change(metric))
            }
        }
    }

    private var lanesView: some View {
        let longest = lanes.map { max($0.comparison.current.duration, $0.comparison.previous.duration) }.max() ?? 1
        return VStack(spacing: 10) {
            ForEach(lanes) { LaneRow(lane: $0, scale: max(longest, 1)) }
            HStack(spacing: 6) {
                Capsule().fill(Theme.text).frame(width: 3, height: 12)
                Text("Same days last week").font(.caption).foregroundStyle(Theme.secondary)
                Spacer()
            }
        }
    }
}

private struct LaneRow: View {
    var lane: WeekCard.Lane
    var scale: Double

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: lane.sport.symbol)
                .foregroundStyle(Theme.color(lane.sport))
                .frame(width: 22)
            Text(lane.sport.title).font(.subheadline.weight(.medium)).frame(width: 76, alignment: .leading)
            GeometryReader { geometry in
                let width = geometry.size.width - 4
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.raised)
                    Capsule()
                        .fill(Theme.color(lane.sport))
                        .frame(width: max(lane.comparison.current.duration / scale * width, 0))
                    if lane.comparison.previous.duration > 0 {
                        Capsule()
                            .fill(Theme.text)
                            .frame(width: 3, height: 20)
                            .offset(x: lane.comparison.previous.duration / scale * width)
                    }
                }
            }
            .frame(height: 14)
            Text(Format.hours(lane.comparison.current.duration))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .frame(width: 68, alignment: .trailing)
        }
        .frame(height: 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(lane.sport.title))
        .accessibilityValue(
            Text(
                "\(Format.hours(lane.comparison.current.duration)), same days last week \(Format.hours(lane.comparison.previous.duration))"
            ))
    }
}
