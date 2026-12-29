import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// The best power held for each duration, against the best of the three months before.
struct PowerCurveCard: View {
    var bests: [Int: Double]
    var before: [Int: Double]
    @State private var position: Double?

    private struct Entry: Identifiable {
        var id: Int
        var duration: Int
        var power: Double
        var before: Double?
    }

    /// Evenly spaced steps: a second matters in a sprint and not in an hour.
    private var entries: [Entry] {
        PowerCurve.durations.filter { bests[$0] != nil }.enumerated().map { index, duration in
            Entry(id: index, duration: duration, power: bests[duration]!, before: before[duration])
        }
    }

    var body: some View {
        let entries = entries
        if entries.count > 2 {
            Card("Power curve") {
                highlights(entries)
                chart(entries)
                if !before.isEmpty {
                    HStack(spacing: 16) {
                        legend("This activity", Theme.power)
                        legend("Best of the 90 days before", Theme.secondary)
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                }
            }
            .accessibilityRegion("power-curve")
        }
    }

    private func highlights(_ entries: [Entry]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .topLeading)], alignment: .leading, spacing: 14) {
            ForEach(entries.filter { [5, 60, 300, 1200].contains($0.duration) }) { entry in
                VStack(alignment: .leading, spacing: 3) {
                    Text(Self.label(entry.duration)).font(.subheadline).foregroundStyle(Theme.secondary)
                    Text("\(Format.whole(entry.power)) W").font(.figure(20)).lineLimit(1).minimumScaleFactor(0.6)
                    if let before = entry.before {
                        Text(entry.power > before ? "90-day best" : "\(Format.share(entry.power / before)) of best")
                            .font(.caption.weight(entry.power > before ? .bold : .regular))
                            .foregroundStyle(entry.power > before ? Theme.text : Theme.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func chart(_ entries: [Entry]) -> some View {
        let selected = position.flatMap { entries[safe: Int($0.rounded())] }
        return Chart {
            ForEach(entries) { entry in
                if let before = entry.before {
                    LineMark(x: .value("Duration", Double(entry.id)), y: .value("Power", before), series: .value("Series", "before"))
                        .foregroundStyle(Theme.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
            ForEach(entries) { entry in
                LineMark(x: .value("Duration", Double(entry.id)), y: .value("Power", entry.power), series: .value("Series", "now"))
                    .foregroundStyle(Theme.power)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let selected {
                RuleMark(x: .value("Duration", Double(selected.id)))
                    .foregroundStyle(Theme.line)
                    .annotation(
                        position: .top, spacing: 0,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                    ) {
                        ChartReadout(title: Self.label(selected.duration), rows: rows(selected))
                    }
                PointMark(x: .value("Duration", Double(selected.id)), y: .value("Power", selected.power))
                    .foregroundStyle(Theme.power)
                    .symbolSize(70)
            }
        }
        .chartXScale(domain: 0...Double(max(entries.count - 1, 1)))
        .chartYScale(domain: .automatic(includesZero: true))
        .chartXAxis {
            AxisMarks(values: entries.map { Double($0.id) }) { mark in
                AxisValueLabel(collisionResolution: .greedy) {
                    if let index = mark.as(Double.self), let entry = entries[safe: Int(index)] {
                        Text(Self.label(entry.duration))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { mark in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel { if let number = mark.as(Double.self) { Text("\(Format.whole(number)) W") } }
            }
        }
        .chartCursor($position)
        .frame(height: 190)
    }

    private func rows(_ entry: Entry) -> [ChartReadout.Row] {
        var rows = [
            ChartReadout.Row(
                name: String(localized: "This activity"), value: "\(Format.whole(entry.power)) W", color: Theme.power)
        ]
        if let before = entry.before {
            rows.append(
                .init(
                    name: String(localized: "Best of the 90 days before"), value: "\(Format.whole(before)) W",
                    color: Theme.secondary))
        }
        return rows
    }

    private func legend(_ title: LocalizedStringResource, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 14, height: 3)
            Text(title)
        }
    }

    private static func label(_ seconds: Int) -> String {
        switch seconds {
        case ..<60: String(localized: "\(seconds) s", comment: "Seconds")
        case ..<3600: String(localized: "\(seconds / 60) min", comment: "Minutes")
        default: String(localized: "\(seconds / 3600) h", comment: "Hours")
        }
    }
}
