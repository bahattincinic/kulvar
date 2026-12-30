import Foundation

/// A loop for the workouts of the demo: latitude, longitude and metres of height.
public enum DemoLoop {
    public static var points: [(latitude: Double, longitude: Double, altitude: Double)] {
        DemoRoute.centralPark.points.map { ($0.latitude, $0.longitude, $0.altitude) }
    }
}

/// A real loop, repeated for as long as an activity needs. Shapes come from BRouter,
/// © OpenStreetMap contributors (ODbL).
struct DemoRoute: Sendable {
    struct Point {
        var latitude: Double
        var longitude: Double
        var altitude: Double
    }

    static let centralPark = DemoRoute(resource: "central-park")
    static let sellaRonda = DemoRoute(resource: "sella-ronda")

    fileprivate let points: [Point]
    private let distances: [Double]
    let climbPerMetre: Double

    private init(resource: String) {
        let url = Bundle.module.url(forResource: resource, withExtension: "json")!
        let raw = try! JSONDecoder().decode([[Double]].self, from: Data(contentsOf: url))
        points = raw.map { Point(latitude: $0[1], longitude: $0[0], altitude: $0[2]) }
        var distances = [0.0]
        var climb = 0.0
        for (from, to) in zip(points, points.dropFirst()) {
            let north = (to.latitude - from.latitude) * 111_320
            let east = (to.longitude - from.longitude) * 111_320 * cos(from.latitude * .pi / 180)
            distances.append(distances.last! + hypot(north, east))
            climb += max(0, to.altitude - from.altitude)
        }
        self.distances = distances
        climbPerMetre = climb / distances.last!
    }

    func point(at distance: Double) -> Point {
        let target = distance.truncatingRemainder(dividingBy: distances.last!)
        var low = 0
        var high = distances.count - 1
        while low + 1 < high {
            let middle = (low + high) / 2
            if distances[middle] <= target { low = middle } else { high = middle }
        }
        let share = (target - distances[low]) / max(distances[high] - distances[low], 0.001)
        func mix(_ path: KeyPath<Point, Double>) -> Double {
            points[low][keyPath: path] * (1 - share) + points[high][keyPath: path] * share
        }
        return Point(latitude: mix(\.latitude), longitude: mix(\.longitude), altitude: mix(\.altitude))
    }

    func gradient(at distance: Double) -> Double {
        // Over 300 m, because legs answer a hill, not a kerb.
        (point(at: distance + 150).altitude - point(at: max(distance - 150, 0)).altitude) / 300
    }
}
