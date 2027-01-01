import KulvarModel
import KulvarStats
import SwiftUI

/// How a run was run. Each figure opens its course along the way.
struct RunningFormCard: View {
    var readings: Readings
    var profile: TrackProfile?
    var cursor: TrackCursor
    @State private var chosen: Measure?

    fileprivate enum Measure: String, CaseIterable, Identifiable {
        case cadence, stride, contact, balance, oscillation, ratio

        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .cadence: "Cadence"
            case .stride: "Stride length"
            case .contact: "Ground contact"
            case .balance: "Left and right"
            case .oscillation: "Up and down"
            case .ratio: "Vertical ratio"
            }
        }

        var meaning: LocalizedStringResource {
            switch self {
            case .cadence: "Steps a minute, both feet together. It rises with speed."
            case .stride: "From one step to the next. Together with cadence it makes your speed."
            case .contact: "How long a foot stays on the ground. It gets shorter as you run faster, and often longer as you tire."
            case .balance: "How the time on the ground is shared between the left foot and the right. Close to even is usual."
            case .oscillation: "How far your body moves up and down with each step."
            case .ratio: "Up and down compared with the length of a step. A lower figure means more of the effort goes forward."
            }
        }

        var average: KeyPath<Readings, Double?> {
            switch self {
            case .cadence: \.cadence
            case .stride: \.strideLength
            case .contact: \.groundContact
            case .balance: \.contactBalance
            case .oscillation: \.verticalOscillation
            case .ratio: \.verticalRatio
            }
        }

        var course: KeyPath<TrackProfile.Point, Double?> {
            switch self {
            case .cadence: \.cadence
            case .stride: \.strideLength
            case .contact: \.groundContact
            case .balance: \.contactBalance
            case .oscillation: \.verticalOscillation
            case .ratio: \.verticalRatio
            }
        }

        func format(_ value: Double) -> String {
            switch self {
            case .cadence: "\(Format.whole(value)) spm"
            case .stride: "\(value.formatted(.number.precision(.fractionLength(2)))) m"
            case .contact: "\(Format.whole(value)) ms"
            case .balance: "\(Format.tenths(value * 100)) / \(Format.tenths(100 - value * 100))"
            case .oscillation: "\(Format.tenths(value)) cm"
            case .ratio: value.formatted(.percent.precision(.fractionLength(1)))
            }
        }

        /// The recording counts the turns of one leg, and people count steps.
        func formatCourse(_ value: Double) -> String { format(self == .cadence ? value * 2 : value) }
    }

    var body: some View {
        let measures = Measure.allCases.filter { readings[keyPath: $0.average] != nil }
        if let first = measures.first {
            let shown = chosen.flatMap { measures.contains($0) ? $0 : nil } ?? first
            Card("Running form", symbol: "figure.run") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    ForEach(measures) { measure in tile(measure, isShown: measure == shown) }
                }
                Text(shown.meaning).font(.subheadline).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                if let profile, profile.points.count(where: { $0[keyPath: shown.course] != nil }) > 1 {
                    TrackChart(
                        title: shown.title, profile: profile, cursor: cursor, style: .line(Theme.good), value: shown.course,
                        format: shown.formatCourse
                    )
                    .id(shown)
                }
            }
            .accessibilityRegion("running-form")
        }
    }

    private func tile(_ measure: Measure, isShown: Bool) -> some View {
        Button {
            chosen = measure
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(measure.title).font(.caption).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.8)
                FigureText(readings[keyPath: measure.average].map(measure.format) ?? "", size: 19).minimumScaleFactor(0.6)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isShown ? Theme.good.opacity(0.13) : Theme.raised, in: .rect(cornerRadius: 11))
            .overlay { if isShown { RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.good) } }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isShown ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("form-\(measure.rawValue)")
    }
}

/// How the lengths of a pool were swum.
struct StrokeCard: View {
    var readings: Readings

    var body: some View {
        if readings.swolf != nil || readings.cadence != nil {
            Card("Stroke", symbol: "figure.pool.swim") {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 128), spacing: 16, alignment: .leading)], alignment: .leading, spacing: 18
                ) {
                    if let value = readings.swolf { StatTile(title: "SWOLF", value: Format.whole(value)) }
                    if let value = readings.cadence { StatTile(title: "Strokes a minute", value: Format.whole(value)) }
                    if let value = readings.strokesPerLength { StatTile(title: "Strokes a length", value: Format.tenths(value)) }
                    if let value = readings.strokeDistance {
                        StatTile(title: "Metres a stroke", value: "\(value.formatted(.number.precision(.fractionLength(2)))) m")
                    }
                    if let value = readings.poolLength { StatTile(title: "Pool", value: Format.metres(value)) }
                }
                if readings.swolf != nil {
                    Text("SWOLF is the seconds and the strokes of one length added up. Compare it only in pools of the same length.")
                        .font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            .accessibilityRegion("stroke")
        }
    }
}

extension Readings {
    /// What Garmin says the session was mainly good for.
    var benefitTitle: String? {
        switch benefit {
        case "RECOVERY": String(localized: "Recovery")
        case "AEROBIC_BASE": String(localized: "Aerobic base")
        case "TEMPO": String(localized: "Tempo")
        case "LACTATE_THRESHOLD": String(localized: "Threshold")
        case "VO2MAX": String(localized: "VO₂ max")
        case "ANAEROBIC_CAPACITY": String(localized: "Anaerobic capacity")
        case "SPEED": String(localized: "Speed")
        default: nil
        }
    }
}
