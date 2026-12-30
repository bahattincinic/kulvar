import KulvarModel
import KulvarStats
import SwiftUI

/// This week against the same days of last week: a headline, then every sport in its own lane.
struct WeekCard: View {
    private let summary: WeekSummary

    init(activities: [Activity], now: Date) { summary = WeekSummary(activities: activities, now: now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(summary.week.title).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            Headline(figure: Format.hours(summary.comparison.current.duration), sentence: summary.sentence, size: 60)
            LaneTrack(lanes: summary.lanes, week: summary.week)
            HStack(alignment: .top, spacing: 16) {
                ForEach([Metric.distance, .elevation, .count]) { metric in
                    StatTile(
                        title: metric.title, value: metric.format(summary.comparison.current[metric]),
                        change: summary.comparison.change(metric))
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Lit by the sport that led the week.
            let light = summary.leader.map(Theme.color) ?? Theme.accent
            Theme.card.overlay(
                RadialGradient(
                    colors: [light.opacity(0.34), light.opacity(0.08), .clear], center: .topTrailing,
                    startRadius: 0, endRadius: 620))
        }
        .clipShape(.rect(cornerRadius: Theme.corner))
        .accessibilityRegion("week-card")
    }
}

/// The sports as lanes of one track, each running as far as its time this week.
private struct LaneTrack: View {
    var lanes: [WeekSummary.Lane]
    var week: Period
    @Environment(AppModel.self) private var model

    var body: some View {
        let longest = lanes.map { max($0.comparison.current.duration, $0.comparison.previous.duration) }.max() ?? 1
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                VStack(spacing: 0) {
                    ForEach(lanes) { lane in
                        // Room at the end, so the leader still has track ahead.
                        Button { model.showActivities(ActivityFilter(sport: lane.sport, dates: week.interval)) } label: {
                            LaneRow(lane: lane, scale: max(longest * 1.08, 1))
                        }
                        .buttonStyle(.plain)
                        .help("Show these activities")
                        .accessibilityIdentifier("lane-\(lane.sport.rawValue)")
                        if lane.id != lanes.last?.id { Rectangle().fill(Theme.text.opacity(0.14)).frame(height: 1) }
                    }
                }
                .background(Theme.background.opacity(0.55), in: .rect(cornerRadius: 14))
                .clipShape(.rect(cornerRadius: 14))
                // Beside the track, where no lane or mark can run into them.
                VStack(alignment: .trailing, spacing: 1) {
                    ForEach(lanes) { lane in
                        Text(Format.hours(lane.comparison.current.duration))
                            .fontWeight(.bold)
                            .monospacedDigit()
                            .frame(height: 46)
                    }
                }
                .fixedSize()
                .accessibilityHidden(true)
            }
            HStack(spacing: 6) {
                Capsule().fill(Theme.text).frame(width: 3, height: 12)
                Text("Same day last week").font(.caption).foregroundStyle(Theme.secondary)
            }
        }
    }
}

private struct LaneRow: View {
    var lane: WeekSummary.Lane
    var scale: Double
    @State private var isHovered = false

    var body: some View {
        let color = Theme.color(lane.sport)
        GeometryReader { geometry in
            let width = geometry.size.width
            let reach = max(lane.comparison.current.duration / scale * width, 0)
            ZStack(alignment: .leading) {
                LinearGradient(colors: [color.opacity(0.35), color], startPoint: .leading, endPoint: .trailing)
                    .frame(width: reach)
                    .clipShape(.rect(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 10, topTrailingRadius: 10))
                if lane.comparison.previous.duration > 0 {
                    Capsule()
                        .fill(Theme.text)
                        .frame(width: 3)
                        .padding(.vertical, 5)
                        .offset(x: lane.comparison.previous.duration / scale * width)
                }
                HStack(spacing: 10) {
                    Image(systemName: lane.sport.symbol).frame(width: 24)
                    Text(lane.sport.title).fontWeight(.semibold)
                }
                .shadow(color: .black.opacity(0.55), radius: 3)
                .padding(.horizontal, 14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(height: 46)
        .background(Theme.text.opacity(isHovered ? 0.08 : 0))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(lane.sport.title))
        .accessibilityValue(
            Text(
                "\(Format.hours(lane.comparison.current.duration)), same days last week \(Format.hours(lane.comparison.previous.duration))"
            ))
    }
}
