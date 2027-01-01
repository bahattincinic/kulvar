#if os(iOS)
    import MapKit
    import SwiftUI

    /// A still map with the route on it.
    enum RoutePicture {
        enum Style: Hashable { case map, satellite }

        /// `insets` keep the route clear of what is written on the map. `displayScale` must be the screen's own,
        /// as maps refuse any other. Nil when the map cannot be loaded.
        @MainActor static func make(
            _ route: [CLLocationCoordinate2D], style: Style, size: CGSize, insets: EdgeInsets, displayScale: CGFloat
        ) async -> UIImage? {
            guard route.count > 1 else { return nil }
            let points = route.map(MKMapPoint.init)
            let bounds = points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 0, height: 0))) }
            let room = CGSize(width: size.width - insets.leading - insets.trailing, height: size.height - insets.top - insets.bottom)
            // Map points for each point of the picture. Closer than two metres there is nothing left to see.
            let closest = 2 * MKMapPointsPerMeterAtLatitude(route[0].latitude)
            let scale = max(bounds.width / room.width, bounds.height / room.height, closest)
            let options = MKMapSnapshotter.Options()
            options.mapRect = MKMapRect(
                x: bounds.midX - (insets.leading + room.width / 2) * scale, y: bounds.midY - (insets.top + room.height / 2) * scale,
                width: size.width * scale, height: size.height * scale)
            options.size = size
            switch style {
            case .map:
                let map = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
                map.pointOfInterestFilter = .excludingAll
                options.preferredConfiguration = map
            case .satellite: options.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat)
            }
            options.traitCollection = UITraitCollection { traits in
                traits.userInterfaceStyle = .dark
                traits.displayScale = displayScale
            }
            guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
            format.opaque = true
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                snapshot.image.draw(at: .zero)
                let line = UIBezierPath()
                for (index, coordinate) in route.enumerated() {
                    let point = snapshot.point(for: coordinate)
                    index == 0 ? line.move(to: point) : line.addLine(to: point)
                }
                (line.lineCapStyle, line.lineJoinStyle) = (.round, .round)
                UIColor.black.withAlphaComponent(0.6).setStroke()
                line.lineWidth = 7.5
                line.stroke()
                UIColor(Theme.brand).setStroke()
                line.lineWidth = 4
                line.stroke()
            }
        }
    }
#endif
