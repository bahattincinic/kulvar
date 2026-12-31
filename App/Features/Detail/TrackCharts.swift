import Charts
import KulvarModel
import KulvarStats
import SwiftUI

/// Elevation, pace, heart rate and power on one shared axis, each in its own chart with its own scale.
struct TrackCharts: View {
    var profile: TrackProfile
    var sport: Sport
    var cursor: TrackCursor

    var body: some View {
        // A barometer also runs during strength work, where a profile over distance means nothing.
        let hasProfile = profile.hasAltitude && profile.distance > 0
        if hasProfile || has(\.speed) || has(\.heartRate) || has(\.power) || hasCrank {
            Card {
                VStack(alignment: .leading, spacing: 26) {
                    if hasProfile {
                        VStack(alignment: .leading, spacing: 10) {
                            TrackChart(
                                title: "Elevation", profile: profile, cursor: cursor, style: .elevation,
                                value: \.altitude, format: Format.metres)
                            GradientLegend()
                        }
                    }
                    if has(\.speed) {
                        TrackChart(
                            title: sport == .ride ? "Speed" : "Pace", profile: profile, cursor: cursor,
                            style: .line(Theme.speed), value: \.speed,
                            format: { Format.effort($0, sport: sport) ?? "–" })
                    }
                    if has(\.heartRate) {
                        TrackChart(
                            title: "Heart rate", profile: profile, cursor: cursor, style: .line(Theme.heart),
                            value: \.heartRate, format: { "\(Format.whole($0)) bpm" })
                    }
                    if has(\.power) {
                        TrackChart(
                            title: "Power", profile: profile, cursor: cursor, style: .line(Theme.power),
                            value: \.power, format: { "\(Format.whole($0)) W" })
                    }
                    if hasCrank {
                        TrackChart(
                            title: "Cadence", profile: profile, cursor: cursor, style: .line(Theme.good),
                            value: \.cadence, format: { "\(Format.whole($0)) rpm" })
                    }
                }
            }
        }
    }

    /// Steps have a card of their own.
    private var hasCrank: Bool { sport == .ride && has(\.cadence) }

    private func has(_ value: KeyPath<TrackProfile.Point, Double?>) -> Bool {
        profile.points.count { $0[keyPath: value] != nil } > 1
    }
}

struct TrackChart: View {
    enum Style {
        /// A filled profile coloured by gradient, like the route on the map.
        case elevation
        case line(Color)
    }

    let title: LocalizedStringResource
    let profile: TrackProfile
    let cursor: TrackCursor
    let style: Style
    let value: KeyPath<TrackProfile.Point, Double?>
    let format: (Double) -> String
    @State private var position: Double?

    /// Indoor strength work covers no distance, so its charts run along time.
    private var usesDistance: Bool { profile.distance > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                CursorReadout(cursor: cursor, usesDistance: usesDistance, value: value, format: format)
            }
            TrackPlot(points: profile.points, usesDistance: usesDistance, style: style, value: value, format: format)
                .equatable()
                .chartOverlay { proxy in LapBand(cursor: cursor, proxy: proxy, usesDistance: usesDistance) }
                .chartOverlay { proxy in CursorLine(cursor: cursor, proxy: proxy, usesDistance: usesDistance) }
                .chartCursor($position)
                .frame(height: 150)
        }
        .onChange(of: position) { _, new in cursor.point = new.flatMap(point) }
        .accessibilityRegion("chart-\(title.key.lowercased().replacing(" ", with: "-"))")
    }

    private func point(at position: Double) -> TrackProfile.Point? {
        usesDistance
            ? profile.point(atDistance: position * 1000)
            : profile.points.min { abs($0.elapsed / 60 - position) < abs($1.elapsed / 60 - position) }
    }
}

/// The plot itself. It never reads the cursor, so following the pointer does not redraw 1,500 points.
private struct TrackPlot: View, @preconcurrency Equatable {
    let points: [TrackProfile.Point]
    let usesDistance: Bool
    let style: TrackChart.Style
    let value: KeyPath<TrackProfile.Point, Double?>
    let format: (Double) -> String

    static func == (left: TrackPlot, right: TrackPlot) -> Bool {
        left.value == right.value && left.points.count == right.points.count && left.points.last == right.points.last
    }

    var body: some View {
        let known = points.filter { $0[keyPath: value] != nil }
        let domain = domain(known.map { $0[keyPath: value]! })
        Chart {
            switch style {
            case .elevation:
                AreaPlot(
                    known, x: .value("Position", \.kilometres), yStart: .value("Base", \.zero),
                    yEnd: .value("Altitude", \.altitudeOrZero)
                )
                .foregroundStyle(gradientFill(known))
                .opacity(0.35)
                LinePlot(known, x: .value("Position", \.kilometres), y: .value("Altitude", \.altitudeOrZero))
                    .foregroundStyle(gradientFill(known))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
            case .line(let color):
                ForEach(known) { point in
                    LineMark(
                        x: .value("Position", usesDistance ? point.kilometres : point.elapsed / 60),
                        y: .value("Value", min(max(point[keyPath: value]!, domain.lowerBound), domain.upperBound)))
                }
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
        }
        .chartYScale(domain: domain)
        .chartXScale(domain: 0...max(usesDistance ? (known.last?.kilometres ?? 1) : (known.last?.elapsed ?? 60) / 60, 0.01))
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { mark in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel { if let number = mark.as(Double.self) { Text(format(number)) } }
            }
        }
        .chartXAxis {
            AxisMarks { mark in
                AxisValueLabel {
                    if let number = mark.as(Double.self) {
                        Text(
                            usesDistance
                                ? "\(number.formatted()) km"
                                : String(localized: "\(number.formatted()) min", comment: "Minutes on an axis"))
                    }
                }
            }
        }
        .chartPlotStyle { $0.clipped() }
    }

    /// Leaves out the top and bottom one percent, so a GPS spike does not flatten the rest.
    private func domain(_ values: [Double]) -> ClosedRange<Double> {
        let sorted = values.sorted()
        guard let first = sorted.first, let last = sorted.last else { return 0...1 }
        var (low, high) = (first, last)
        if case .line = style {
            low = sorted[sorted.count / 100]
            high = sorted[sorted.count - 1 - sorted.count / 100]
        }
        let margin = max((high - low) * 0.12, 1e-1)
        return max(low - margin, first >= 0 ? 0 : -.infinity)...(high + margin)
    }

    private func gradientFill(_ points: [TrackProfile.Point]) -> LinearGradient {
        let length = max(points.last?.kilometres ?? 1, 0.001)
        var stops: [Gradient.Stop] = []
        var step: Int?
        for point in points where Theme.gradientStep(point.gradient) != step {
            let location = point.kilometres / length
            if let step { stops.append(.init(color: Theme.gradientSteps[step].color, location: location)) }
            step = Theme.gradientStep(point.gradient)
            stops.append(.init(color: Theme.gradientSteps[step!].color, location: location))
        }
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }
}

extension TrackProfile.Point {
    fileprivate var kilometres: Double { distance / 1000 }
    fileprivate var altitudeOrZero: Double { altitude ?? 0 }
    fileprivate var zero: Double { -500 }
}

private struct CursorReadout: View {
    var cursor: TrackCursor
    var usesDistance: Bool
    var value: KeyPath<TrackProfile.Point, Double?>
    var format: (Double) -> String

    var body: some View {
        if let point = cursor.point, let number = point[keyPath: value] {
            HStack(spacing: 8) {
                Text(format(number)).fontWeight(.semibold)
                if value == \.altitude, let gradient = point.gradient { Text(Format.percent(gradient)) }
                Text(usesDistance ? Format.kilometres(point.distance) : Format.clock(point.elapsed))
                    .foregroundStyle(Theme.secondary)
            }
            .font(.callout)
            .monospacedDigit()
        }
    }
}

/// Dims everything outside the chosen lap.
private struct LapBand: View {
    var cursor: TrackCursor
    var proxy: ChartProxy
    var usesDistance: Bool

    var body: some View {
        GeometryReader { geometry in
            if let first = cursor.lapPoints.first, let last = cursor.lapPoints.last, let frame = proxy.plotFrame,
                let from = proxy.position(forX: position(first)), let to = proxy.position(forX: position(last))
            {
                let plot = geometry[frame]
                let shade = Theme.card.opacity(0.72)
                shade.frame(width: max(from, 0), height: plot.height).offset(x: plot.minX, y: plot.minY)
                shade.frame(width: max(plot.width - to, 0), height: plot.height).offset(x: plot.minX + to, y: plot.minY)
            }
        }
        .allowsHitTesting(false)
    }

    private func position(_ point: TrackProfile.Point) -> Double {
        usesDistance ? point.kilometres : point.elapsed / 60
    }
}

private struct CursorLine: View {
    var cursor: TrackCursor
    var proxy: ChartProxy
    var usesDistance: Bool

    var body: some View {
        GeometryReader { geometry in
            if let point = cursor.point, let frame = proxy.plotFrame,
                let x = proxy.position(forX: usesDistance ? point.kilometres : point.elapsed / 60)
            {
                Rectangle()
                    .fill(Theme.text)
                    .frame(width: 1, height: geometry[frame].height)
                    .offset(x: geometry[frame].minX + x, y: geometry[frame].minY)
            }
        }
        .allowsHitTesting(false)
    }
}
