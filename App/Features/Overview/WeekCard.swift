import KulvarModel
import KulvarStats
import SwiftUI

/// The week in one figure, on the track.
struct WeekCard: View {
    var summary: WeekSummary
    @Environment(\.isWideLayout) private var isWide
    @Environment(\.fillsRow) private var fillsRow

    var body: some View {
        let totals = summary.comparison.current
        VStack(alignment: .leading, spacing: 0) {
            Text("Total time")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .tracking(1.6)
                .foregroundStyle(.white.opacity(0.8))
            FigureText(Format.hours(totals.duration), size: isWide ? 72 : 48)
                .minimumScaleFactor(0.6)
                .padding(.top, isWide ? 14 : 8)
            change.padding(.top, 4)
            Spacer(minLength: isWide ? 30 : 22)
            ViewThatFits(in: .horizontal) {
                figures(spacing: isWide ? 36 : 18)
                figures(spacing: 14)
            }
        }
        .foregroundStyle(.white)
        .padding(isWide ? 30 : 20)
        .frame(maxWidth: .infinity, minHeight: isWide ? 290 : 212, maxHeight: fillsRow ? .infinity : nil, alignment: .topLeading)
        .background { TrackBackground() }
        .clipShape(.rect(cornerRadius: Theme.corner))
        .environment(\.colorScheme, .dark)
        .accessibilityRegion("week-card")
    }

    @ViewBuilder private var change: some View {
        if let change = summary.comparison.change(.duration) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Label(
                    Format.share(change),
                    systemImage: change > 0.005 ? "arrow.up.right" : change < -0.005 ? "arrow.down.right" : "equal"
                )
                .labelStyle(TightLabelStyle())
                .fontWeight(.semibold)
                // More is not better, but this is the one number people look for.
                .foregroundStyle(change > 0.005 ? Theme.good : .white)
                Text(!summary.isCurrent ? "vs the week before" : isWide ? "vs the same days last week" : "vs last week")
                    .foregroundStyle(.white.opacity(0.8))
            }
            .font(.subheadline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(summary.sentence))
        } else {
            Text(summary.isCurrent ? "Nothing by this day last week, so everything counts." : "The week before was a rest week.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func figures(spacing: CGFloat) -> some View {
        HStack(alignment: .top, spacing: spacing) {
            figure(.distance, "point.topleft.down.to.point.bottomright.curvepath")
            figure(.elevation, "mountain.2")
            figure(.count, "checkmark.circle")
        }
    }

    private func figure(_ metric: Metric, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(metric.title)
            } icon: {
                Image(systemName: symbol)
            }
            .labelStyle(TightLabelStyle())
            .font(isWide ? .subheadline : .caption)
            .minimumScaleFactor(0.7)
            .foregroundStyle(.white.opacity(0.8))
            FigureText(metric.format(summary.comparison.current[metric]), size: isWide ? 25 : 20).minimumScaleFactor(0.7)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// Every sport in its own lane, with a mark where it was a week earlier. A lane opens its activities.
struct SportsCard: View {
    var summary: WeekSummary
    @Environment(AppRouter.self) private var router

    var body: some View {
        let lanes = summary.lanes.sorted { $0.comparison.current.duration > $1.comparison.current.duration }
        let longest = lanes.map { max($0.comparison.current.duration, $0.comparison.previous.duration) }.max() ?? 1
        Card {
            CardHeader("Sports") {
                HStack(spacing: 6) {
                    Capsule().fill(Theme.secondary).frame(width: 2, height: 11)
                    Text(summary.isCurrent ? "Same day last week" : "The week before")
                }
                .font(.caption)
                .foregroundStyle(Theme.secondary)
            }
            if lanes.isEmpty {
                Text("No training in these two weeks.").foregroundStyle(Theme.secondary)
            }
            VStack(spacing: 0) {
                ForEach(lanes) { lane in
                    Button {
                        router.showActivities(ActivityFilter(sport: lane.sport, dates: summary.week.interval))
                    } label: {
                        LaneRow(lane: lane, scale: max(longest * 1.12, 1))
                    }
                    .buttonStyle(.plain)
                    .help("Show these activities")
                    .accessibilityIdentifier("lane-\(lane.sport.rawValue)")
                }
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityRegion("sports-card")
    }
}

private struct LaneRow: View {
    var lane: WeekSummary.Lane
    /// The time that would fill the lane. Longer than the longest, so the leader still has track ahead.
    var scale: Double
    @State private var isHovered = false

    var body: some View {
        let color = Theme.color(lane.sport)
        let (current, previous) = (lane.comparison.current.duration, lane.comparison.previous.duration)
        HStack(spacing: 14) {
            Image(systemName: lane.sport.symbol).font(.system(size: 18)).foregroundStyle(color).frame(width: 24)
            VStack(spacing: 7) {
                HStack {
                    Text(lane.sport.title)
                    Spacer()
                    Text(Format.hours(current)).fontWeight(.semibold).monospacedDigit()
                }
                .font(.callout)
                GeometryReader { geometry in
                    let width = geometry.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.groove).frame(height: 6)
                        if current > 0 { Capsule().fill(color).frame(width: max(current / scale * width, 6), height: 6) }
                        if previous > 0 {
                            Capsule()
                                .fill(Theme.text)
                                .stroke(Theme.card, lineWidth: 1)
                                .frame(width: 3, height: 13)
                                .offset(x: previous / scale * width - 1.5)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 13)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxHeight: .infinity)
        .background(Theme.raised.opacity(isHovered ? 0.7 : 0), in: .rect(cornerRadius: 10))
        .padding(.horizontal, -8)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(lane.sport.title))
        .accessibilityValue(Text("\(Format.hours(current)), same days last week \(Format.hours(previous))"))
    }
}
