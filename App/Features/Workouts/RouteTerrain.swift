import KulvarModel
import KulvarStats
import KulvarWorkouts
import MapKit

extension Route.Point {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    init(_ coordinate: CLLocationCoordinate2D) { self.init(latitude: coordinate.latitude, longitude: coordinate.longitude) }
}

extension Route.Terrain {
    var sport: Sport { isRide ? .ride : .run }

    var title: LocalizedStringResource {
        switch self {
        case .run: "Running"
        case .trail: "Trail running"
        case .road: "Road bike"
        case .gravel: "Gravel bike"
        case .mountain: "Mountain bike"
        }
    }

    /// Kilometres that are often asked for.
    var usualLengths: [Double] {
        switch self {
        case .run: [5, 10, 15, 21]
        case .trail: [5, 10, 20, 30]
        case .road: [30, 50, 80, 120]
        case .gravel: [20, 40, 60, 100]
        case .mountain: [10, 20, 30, 50]
        }
    }
}

extension TrainingStore {
    /// Metres per second on the flat: the middle of the last sessions, slowed for rougher ground.
    func usualSpeed(on terrain: Route.Terrain) -> Double {
        let speeds = activities.lazy.filter { $0.sport == terrain.sport && $0.distance > 2000 }.compactMap(\.averageSpeed).filter { $0 > 0.5 }
            .prefix(15).sorted()
        let known = speeds.isEmpty ? (terrain.isRide ? 27 / 3.6 : 1000 / 360) : speeds[speeds.count / 2]
        return switch terrain {
        case .run, .road: known
        case .trail: known * 0.8
        case .gravel: known * 0.82
        case .mountain: known * 0.6
        }
    }

    /// Where the last session outdoors began, so that a new map opens near home without asking where someone is.
    func usualPlace() async -> CLLocationCoordinate2D? {
        for activity in activities.filter({ [.run, .ride, .walk].contains($0.sport) && $0.distance > 0 }).prefix(6) {
            if let sample = try? await track(for: activity)?.samples.first(where: { $0.latitude != nil && $0.longitude != nil }) {
                return CLLocationCoordinate2D(latitude: sample.latitude!, longitude: sample.longitude!)
            }
        }
        return nil
    }
}
