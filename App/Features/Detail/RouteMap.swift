import KulvarStats
import KulvarWorkouts
import MapKit
import SwiftUI

/// The route, coloured by gradient, with a marker that follows the charts. It fills the space it is given.
struct RouteMap: View {
    private let segments: [Segment]
    private let start: CLLocationCoordinate2D?
    var cursor: TrackCursor
    @Binding var isLarge: Bool
    /// Spots someone wrote something about.
    private var notes: [Route.Point]

    /// A stretch of route in one colour.
    private struct Segment: Identifiable {
        var id: Int
        var step: Int
        var coordinates: [CLLocationCoordinate2D]
    }

    init(profile: TrackProfile, cursor: TrackCursor, isLarge: Binding<Bool>, notes: [Route.Point] = []) {
        _isLarge = isLarge
        self.notes = notes
        self.cursor = cursor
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
        // Still inside the page, or it would swallow scrolling. Pan and zoom happen in the large map.
        map(interactive: false)
            .contentShape(.rect)
            .onTapGesture { isLarge = true }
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
            // A dark casing lifts the line off the map.
            MapPolyline(coordinates: segments.flatMap(\.coordinates))
                .stroke(.black.opacity(0.55), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            ForEach(segments) { segment in
                MapPolyline(coordinates: segment.coordinates)
                    .stroke(
                        Theme.gradientSteps[segment.step].color,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if cursor.lapPoints.count > 1 {
                MapPolyline(coordinates: cursor.lapPoints.compactMap(\.coordinate))
                    .stroke(Theme.text, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            }
            if let start { Annotation("Start", coordinate: start) { marker(Theme.good) }.annotationTitles(.hidden) }
            ForEach(Array(notes.enumerated()), id: \.offset) { _, place in
                Annotation("Note", coordinate: place.coordinate) { marker(Theme.speed) }.annotationTitles(.hidden)
            }
            if let coordinate = cursor.point?.coordinate {
                Annotation("Position", coordinate: coordinate) { marker(Theme.accent) }
                    .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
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

struct GradientLegend: View {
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
