import Charts
import KulvarModel
import SwiftUI

/// Time in each zone. Zones are ordered, so they share one hue from dark to light.
struct ZonesCard: View {
    enum Kind {
        case heartRate, power

        var title: LocalizedStringResource {
            switch self {
            case .heartRate: "Heart rate zones"
            case .power: "Power zones"
            }
        }
    }

    var kind: Kind
    var seconds: [Double]

    private var colors: [Color] {
        switch kind {
        case .heartRate: [0x7A3335, 0x9C4042, 0xC04E50, 0xEB6263, 0xF7A3A3].map { Color(hex: $0) }
        case .power: [0x453C73, 0x584D91, 0x6C5FB0, 0x8172CF, 0x9887EF, 0xB3A6F4, 0xD0C8F9].map { Color(hex: $0) }
        }
    }

    var body: some View {
        let total = seconds.reduce(0, +)
        if total > 0 {
            Card(kind.title) {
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
            .accessibilityRegion(kind == .heartRate ? "zones" : "power-zones")
        }
    }
}

/// Laps as a table. Choosing one marks it on the charts and the map.
struct LapsCard: View {
    var laps: [Track.Lap]
    var sport: Sport
    var cursor: TrackCursor
    var choose: (Int) -> Void
    @Environment(\.isWideLayout) private var isWide

    private var hasPower: Bool { laps.contains { $0.averagePower != nil } }

    var body: some View {
        let fastest = laps.compactMap(\.speed).max() ?? 1
        Card("Laps") {
            VStack(spacing: 0) {
                row {
                    Text("Lap")
                } cells: {
                    cell(Text("Distance"))
                    cell(Text("Time"))
                    cell(Text(verbatim: Format.effortUnit(sport)))
                    cell(Text("Heart rate"))
                    if hasPower { cell(Text("Power")) }
                } bar: {
                    Color.clear.frame(height: 1)
                }
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                ForEach(laps.indices, id: \.self) { index in
                    Button {
                        choose(index)
                    } label: {
                        lapRow(index, fastest: fastest)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(cursor.lap == index ? .isSelected : [])
                    .accessibilityIdentifier("lap-\(index + 1)")
                }
            }
        }
        .accessibilityRegion("laps")
    }

    private func lapRow(_ index: Int, fastest: Double) -> some View {
        let lap = laps[index]
        return row {
            Text("\(index + 1)").foregroundStyle(Theme.secondary)
        } cells: {
            cell(Text(sport == .swim ? Format.metres(lap.distance) : Format.kilometres(lap.distance)))
            cell(Text(Format.clock(lap.duration)))
            cell(Text(Format.effortValue(lap.speed, sport: sport) ?? "–").fontWeight(.semibold))
            cell(Text(lap.averageHeartRate.map(Format.whole) ?? "–"))
            if hasPower { cell(Text(lap.averagePower.map { "\(Format.whole($0)) W" } ?? "–")) }
        } bar: {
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
        .background(cursor.lap == index ? Theme.raised : .clear, in: .rect(cornerRadius: 8))
        .contentShape(.rect)
    }

    private func row(
        @ViewBuilder number: () -> some View, @ViewBuilder cells: () -> some View, @ViewBuilder bar: () -> some View
    ) -> some View {
        HStack(spacing: isWide ? 16 : 8) {
            number().frame(width: 30, alignment: .leading)
            cells()
            // A phone has room for either the watts or the bars.
            if isWide || !hasPower { bar().frame(minWidth: 40, maxWidth: .infinity) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 8)
        .frame(minHeight: 34)
    }

    private func cell(_ text: Text) -> some View {
        text.frame(maxWidth: isWide ? 96 : .infinity, alignment: .trailing)
    }
}

/// Stands above the charts while a lap is chosen, and steps through the laps without leaving them.
struct LapBar: View {
    var laps: [Track.Lap]
    var sport: Sport
    var cursor: TrackCursor
    var choose: (Int?) -> Void

    var body: some View {
        if let index = cursor.lap, let lap = laps[safe: index] {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lap \(index + 1)").font(.headline)
                    Text(summary(lap)).font(.subheadline).monospacedDigit().foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("chosen-lap")
                Spacer()
                button("Previous lap", "chevron.left") { choose(index - 1) }.disabled(index == 0)
                button("Next lap", "chevron.right") { choose(index + 1) }.disabled(index == laps.count - 1)
                button("Show everything", "xmark") { choose(nil) }.accessibilityIdentifier("clear-lap")
            }
            .padding(.leading, 14)
            .padding(.vertical, 6)
            .background(Theme.raised, in: .rect(cornerRadius: 12))
        }
    }

    private func summary(_ lap: Track.Lap) -> String {
        [
            sport == .swim ? Format.metres(lap.distance) : Format.kilometres(lap.distance), Format.clock(lap.duration),
            Format.effort(lap.speed, sport: sport), lap.averageHeartRate.map { "\(Format.whole($0)) bpm" },
            lap.averagePower.map { "\(Format.whole($0)) W" },
        ].compactMap { $0 }.joined(separator: " · ")
    }

    private func button(_ title: LocalizedStringResource, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
            }
            .labelStyle(.iconOnly)
            .frame(width: 40, height: 40)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
                // A bar on a number axis has no width of its own.
                RectangleMark(
                    xStart: .value("Length", Double(index) + 0.65), xEnd: .value("Length", Double(index) + 1.35),
                    yStart: .value("Seconds", 0), yEnd: .value("Seconds", min(length.duration, median * 2))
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
