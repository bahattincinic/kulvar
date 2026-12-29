import KulvarStats
import MapKit
import SwiftUI

/// The route, coloured by gradient, with a marker that follows the charts.
struct RouteMapCard: View {
    private let segments: [Segment]
    private let start: CLLocationCoordinate2D?
    private let hasGradient: Bool
    var cursor: TrackCursor
    @State private var isLarge = false

    /// A stretch of route in one colour.
    private struct Segment: Identifiable {
        var id: Int
        var step: Int
        var coordinates: [CLLocationCoordinate2D]
    }

    init(profile: TrackProfile, cursor: TrackCursor) {
        self.cursor = cursor
        hasGradient = profile.hasAltitude
        var segments: [Segment] = []
        for point in profile.points {
            guard let coordinate = point.coordinate else { continue }
            let step = Theme.gradientStep(point.gradient)
            if segments.last?.step == step {
                segments[segments.count - 1].coordinates.append(coordinate)
            } else {
                // Start where the last stretch ended, so the line has no gaps.
                let joint = segments.last?.coordinates.last
                segments.append(
                    Segment(id: segments.count, step: step, coordinates: [joint, coordinate].compactMap { $0 }))
            }
        }
        self.segments = segments
        start = segments.first?.coordinates.first
    }

    var body: some View {
        VStack(spacing: 0) {
            // Still inside the page, or it would swallow scrolling. Pan and zoom happen in the large map.
            map(interactive: false)
                .frame(height: 380)
                .overlay(alignment: .topTrailing) {
                    Button("Open large map", systemImage: "arrow.up.left.and.arrow.down.right") { isLarge = true }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.bordered)
                        .background(.regularMaterial, in: .rect(cornerRadius: 8))
                        .padding(12)
                        .accessibilityIdentifier("open-map")
                }
                .onTapGesture { isLarge = true }
            if hasGradient { GradientLegend().padding(12) }
        }
        .background(Theme.card)
        .clipShape(.rect(cornerRadius: Theme.corner))
        .accessibilityRegion("route-map")
        .sheet(isPresented: $isLarge) {
            NavigationStack {
                map(interactive: true)
                    .mapControls {
                        MapCompass()
                        MapScaleView()
                    }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isLarge = false }.accessibilityIdentifier("close-map")
                        }
                    }
            }
            #if os(macOS)
                .frame(minWidth: 900, idealWidth: 1100, minHeight: 620, idealHeight: 760)
            #endif
        }
    }

    private func map(interactive: Bool) -> some View {
        Map(interactionModes: interactive ? .all : []) {
            ForEach(segments) { segment in
                MapPolyline(coordinates: segment.coordinates)
                    .stroke(
                        Theme.gradientSteps[segment.step].color,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            if let start { Annotation("Start", coordinate: start) { marker(Theme.good) }.annotationTitles(.hidden) }
            if let coordinate = cursor.point?.coordinate {
                Annotation("Position", coordinate: coordinate) { marker(Theme.accent) }
                    .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
    }

    private func marker(_ color: Color) -> some View {
        Circle().fill(color).stroke(.white, lineWidth: 2.5).frame(width: 14, height: 14)
    }
}

extension TrackProfile.Point {
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

private struct GradientLegend: View {
    var body: some View {
        HStack(spacing: 8) {
            Text("Downhill")
            HStack(spacing: 2) {
                ForEach(Theme.gradientSteps.indices, id: \.self) { index in
                    Rectangle().fill(Theme.gradientSteps[index].color).frame(width: 22, height: 6)
                }
            }
            .clipShape(.capsule)
            Text("Uphill")
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(Theme.secondary)
    }
}
