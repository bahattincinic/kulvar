import Foundation

/// A line on the map to follow.
public struct Route: Codable, Equatable, Hashable, Sendable {
    public var points: [Point]
    public var notes: [Note]
    /// Missing in files from elsewhere.
    public var terrain: Terrain?
    /// Metres per second on the flat, for the time it takes. Without one it is what the athlete usually does.
    public var speed: Double?

    public init(points: [Point], notes: [Note] = [], terrain: Terrain? = nil, speed: Double? = nil) {
        self.points = points
        self.notes = notes
        self.terrain = terrain
        self.speed = speed
    }

    /// What the way is looked for, which decides between a road and a path.
    public enum Terrain: String, CaseIterable, Codable, Sendable { case run, trail, road, gravel, mountain }

    public struct Point: Codable, Equatable, Hashable, Sendable {
        public var latitude: Double
        public var longitude: Double
        public var altitude: Double?

        public init(latitude: Double, longitude: Double, altitude: Double? = nil) {
            self.latitude = latitude
            self.longitude = longitude
            self.altitude = altitude
        }

        /// Metres to another point, over a round earth.
        public func distance(to other: Point) -> Double {
            let radians = Double.pi / 180
            let (a, b) = (latitude * radians, other.latitude * radians)
            let half = pow(sin((b - a) / 2), 2) + cos(a) * cos(b) * pow(sin((other.longitude - longitude) * radians / 2), 2)
            return 2 * 6_371_000 * asin(min(1, sqrt(half)))
        }
    }

    /// Something to do or know at a spot along the way.
    public struct Note: Codable, Equatable, Hashable, Sendable {
        /// Metres from the start.
        public var distance: Double
        public var text: String

        public init(distance: Double, text: String) {
            self.distance = distance
            self.text = text
        }
    }

    /// Metres from the start, for each point.
    public var distances: [Double] {
        var total = 0.0
        return points.indices.map { index in
            if index > 0 { total += points[index - 1].distance(to: points[index]) }
            return total
        }
    }

    public var length: Double { distances.last ?? 0 }
}
