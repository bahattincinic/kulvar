import Foundation
import KulvarModel

/// A track prepared for drawing: thinned out, on one distance axis, with smoothed altitude and gradient.
public struct TrackProfile: Sendable {
    public struct Point: Identifiable, Equatable, Sendable {
        public var id: Int
        /// Seconds since the start.
        public var elapsed: Double
        public var distance: Double
        public var latitude: Double?
        public var longitude: Double?
        public var altitude: Double?
        /// Rise over run, so 0.08 is 8 %.
        public var gradient: Double?
        public var speed: Double?
        public var heartRate: Double?
        public var power: Double?
        /// Turns a minute: of the crank, or of one leg.
        public var cadence: Double?
        public var strideLength: Double?
        public var groundContact: Double?
        public var contactBalance: Double?
        public var verticalOscillation: Double?
        public var verticalRatio: Double?
    }

    public var points: [Point]
    public var start: Date?
    public var hasRoute: Bool
    public var hasAltitude: Bool

    /// Half the width of the window altitude is averaged over. Barometers and GPS jitter below this.
    private static let smoothingRadius = 40.0

    public init(_ track: Track, maximumPoints: Int = 1500) {
        let samples = track.samples
        start = samples.first?.time
        guard let start = samples.first?.time else {
            self.points = []
            hasRoute = false
            hasAltitude = false
            return
        }
        var last = 0.0
        let distances = samples.map { sample -> Double in
            last = max(last, sample.distance ?? last)
            return last
        }
        let altitudes = Self.smooth(samples.map(\.altitude), over: distances, radius: Self.smoothingRadius)

        let count = max(1, Int((Double(samples.count) / Double(maximumPoints)).rounded(.up)))
        var points: [Point] = []
        for lower in stride(from: 0, to: samples.count, by: count) {
            let slice = samples[lower..<min(lower + count, samples.count)]
            let sample = samples[lower]
            var point = Point(
                id: points.count, elapsed: sample.time.timeIntervalSince(start), distance: distances[lower],
                latitude: sample.latitude, longitude: sample.longitude, altitude: altitudes[lower])
            point.speed = Self.mean(slice.map(\.speed))
            point.heartRate = Self.mean(slice.map(\.heartRate))
            point.power = Self.mean(slice.map(\.power))
            point.cadence = Self.mean(slice.map(\.cadence))
            point.strideLength = Self.mean(slice.map(\.strideLength))
            point.groundContact = Self.mean(slice.map(\.groundContact))
            point.contactBalance = Self.mean(slice.map(\.contactBalance))
            point.verticalOscillation = Self.mean(slice.map(\.verticalOscillation))
            point.verticalRatio = Self.mean(slice.map(\.verticalRatio))
            points.append(point)
        }
        Self.addGradients(to: &points)
        self.points = points
        hasRoute = points.count { $0.latitude != nil && $0.longitude != nil } > 1
        hasAltitude = points.count { $0.altitude != nil } > 1
    }

    public var distance: Double { points.last?.distance ?? 0 }

    /// The point nearest to a distance, for following a cursor.
    public func point(atDistance distance: Double) -> Point? {
        guard !points.isEmpty else { return nil }
        var low = 0
        var high = points.count - 1
        while low < high {
            let middle = (low + high) / 2
            if points[middle].distance < distance { low = middle + 1 } else { high = middle }
        }
        if low > 0, distance - points[low - 1].distance < points[low].distance - distance { low -= 1 }
        return points[low]
    }

    /// The points recorded during a lap.
    public func points(in lap: Track.Lap) -> [Point] {
        guard let start else { return [] }
        let from = lap.start.timeIntervalSince(start)
        return points.filter { $0.elapsed >= from && $0.elapsed <= from + lap.duration }
    }

    private static func mean(_ values: [Double?]) -> Double? {
        let known = values.compactMap { $0 }
        return known.isEmpty ? nil : known.reduce(0, +) / Double(known.count)
    }

    /// Averages over a distance window with two moving ends, so long files stay fast.
    private static func smooth(_ values: [Double?], over distances: [Double], radius: Double) -> [Double?] {
        var sum = 0.0
        var known = 0
        var low = 0
        var high = 0
        return values.indices.map { index in
            while high < values.count, distances[high] <= distances[index] + radius {
                if let value = values[high] { (sum, known) = (sum + value, known + 1) }
                high += 1
            }
            while distances[low] < distances[index] - radius {
                if let value = values[low] { (sum, known) = (sum - value, known - 1) }
                low += 1
            }
            return values[index] == nil || known == 0 ? nil : sum / Double(known)
        }
    }

    private static func addGradients(to points: inout [Point]) {
        var back = 0
        for index in points.indices {
            while points[index].distance - points[back].distance > 2 * smoothingRadius, back < index { back += 1 }
            let from = points[max(back - 1, 0)]
            let run = points[index].distance - from.distance
            if run >= smoothingRadius, let top = points[index].altitude, let bottom = from.altitude {
                points[index].gradient = (top - bottom) / run
            }
        }
    }
}
