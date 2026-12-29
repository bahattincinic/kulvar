import Charts
import KulvarModel
import SwiftUI

/// Time in each heart rate zone. Zones are ordered, so they share one hue from dark to light.
struct HeartRateZonesCard: View {
    var seconds: [Double]

    private let colors = [0x7A3335, 0x9C4042, 0xC04E50, 0xEB6263, 0xF7A3A3].map { Color(hex: $0) }

    var body: some View {
        let total = seconds.reduce(0, +)
        if total > 0 {
            Card("Heart rate zones") {
                VStack(spacing: 10) {
                    ForEach(seconds.indices.reversed(), id: \.self) { index in
                        HStack(spacing: 12) {
                            Text("Zone \(index + 1)").font(.subheadline).frame(width: 64, alignment: .leading)
                            GeometryReader { geometry in
                                Capsule()
                                    .fill(colors[min(index, colors.count - 1)])
                                    .frame(width: max(seconds[index] / (seconds.max() ?? 1) * geometry.size.width, 2))
                            }
                            .frame(height: 12)
                            Text(Format.clock(seconds[index])).frame(width: 66, alignment: .trailing)
                            Text((seconds[index] / total).formatted(.percent.precision(.fractionLength(0))))
                                .foregroundStyle(Theme.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                        .font(.subheadline)
                        .monospacedDigit()
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .accessibilityRegion("zones")
        }
    }
}

struct LapsCard: View {
    var laps: [Track.Lap]
    var sport: Sport

    var body: some View {
        let fastest = laps.compactMap(\.speed).max() ?? 1
        Card("Laps") {
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 9) {
                GridRow {
                    Text("Lap").gridColumnAlignment(.leading)
                    Text("Distance")
                    Text("Time")
                    Text(sport == .ride ? "Speed" : "Pace")
                    Text("Heart rate")
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                ForEach(laps.indices, id: \.self) { index in
                    let lap = laps[index]
                    GridRow {
                        Text("\(index + 1)").foregroundStyle(Theme.secondary)
                        Text(sport == .swim ? Format.metres(lap.distance) : Format.kilometres(lap.distance))
                        Text(Format.clock(lap.duration))
                        Text(Format.effort(lap.speed, sport: sport) ?? "–").fontWeight(.semibold)
                        Text(lap.averageHeartRate.map(Format.whole) ?? "–")
                        GeometryReader { geometry in
                            Capsule()
                                .fill(Theme.speed)
                                .frame(width: max((lap.speed ?? 0) / fastest * geometry.size.width, 0))
                        }
                        .frame(height: 6)
                        .accessibilityHidden(true)
                    }
                    .font(.callout)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            }
        }
        .accessibilityRegion("laps")
    }
}

/// Seconds per pool length: a flat row of bars is an even swim.
struct PoolLengthsCard: View {
    var lengths: [Track.PoolLength]
    @State private var cursor: Int?

    var body: some View {
        let known = lengths.enumerated().filter { $0.element.duration > 0 }
        let median = known.map(\.element.duration).sorted()[safe: known.count / 2] ?? 0
        Card("Pool lengths", subtitle: subtitle(median)) {
            Chart(known, id: \.offset) { index, length in
                BarMark(
                    x: .value("Length", index + 1), y: .value("Seconds", min(length.duration, median * 2)),
                    width: .ratio(0.7)
                )
                .foregroundStyle(Theme.color(.swim))
                .opacity(cursor == nil || cursor == index + 1 ? 1 : 0.45)
            }
            .chartXScale(domain: 0...(lengths.count + 1))
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel()
                }
            }
            .chartYAxisLabel { Text("seconds") }
            .chartCursor($cursor)
            .frame(height: 150)
        }
        .accessibilityRegion("pool-lengths")
    }

    private func subtitle(_ median: Double) -> String {
        guard let cursor, let length = lengths[safe: cursor - 1] else {
            return String(localized: "Typical \(Format.clock(median))")
        }
        let strokes = length.strokes.map { String(localized: "\($0) strokes") }
        return ([String(localized: "Length \(cursor)"), Format.clock(length.duration)] + [strokes].compactMap { $0 })
            .joined(separator: " · ")
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
