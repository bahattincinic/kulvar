import Foundation
import KulvarModel

/// What was measured during a workout, every kind of reading apart and each with its own times. That is how Apple Health
/// and Polar keep them.
public struct Recording: Equatable, Sendable {
    public struct Place: Equatable, Sendable {
        public var time: Date
        public var latitude: Double
        public var longitude: Double
        public var altitude: Double?
        public var speed: Double?

        public init(time: Date, latitude: Double, longitude: Double, altitude: Double? = nil, speed: Double? = nil) {
            self.time = time
            self.latitude = latitude
            self.longitude = longitude
            self.altitude = altitude
            self.speed = speed
        }
    }

    public struct Reading: Equatable, Sendable {
        public var time: Date
        public var value: Double

        public init(time: Date, value: Double) {
            self.time = time
            self.value = value
        }
    }

    /// Metres covered between two moments.
    public struct Stretch: Equatable, Sendable {
        public var start: Date
        public var end: Date
        public var distance: Double

        public init(start: Date, end: Date, distance: Double) {
            self.start = start
            self.end = end
            self.distance = distance
        }
    }

    public var places: [Place]
    public var heartRate: [Reading]
    public var power: [Reading]
    public var stretches: [Stretch]
    public var lengths: [Track.PoolLength]

    /// Everything is expected in the order of time.
    public init(
        places: [Place] = [], heartRate: [Reading] = [], power: [Reading] = [], stretches: [Stretch] = [],
        lengths: [Track.PoolLength] = []
    ) {
        self.places = places
        self.heartRate = heartRate
        self.power = power
        self.stretches = stretches
        self.lengths = lengths
    }

    // MARK: - Track

    /// The readings on one time line, or nil when there is nothing to draw.
    public func track(sport: Sport) -> Track? {
        let line = distanceLine
        let route = Dictionary(places.map { ($0.time, $0) }, uniquingKeysWith: { first, _ in first })
        let times =
            places.isEmpty
            ? Set(heartRate.map(\.time) + power.map(\.time) + line.points.map(\.time)).sorted()
            : route.keys.sorted()
        guard times.count > 1 else { return nil }
        var rates = Latest(heartRate, holding: 30)
        var powers = Latest(power, holding: 10)
        let samples = times.map { time in
            let place = route[time]
            return Track.Sample(
                time: time, latitude: place?.latitude, longitude: place?.longitude, altitude: place?.altitude,
                distance: line.isEmpty ? nil : line.distance(at: time),
                speed: place?.speed ?? line.speed(at: time), heartRate: rates.value(at: time),
                power: powers.value(at: time))
        }
        return Track(samples: samples, laps: laps(sport: sport, line: line), lengths: lengths)
    }

    /// Without laps of its own a recording has none that every app agrees on, so they are cut at round distances. A pool has its lengths.
    private func laps(sport: Sport, line: DistanceLine) -> [Track.Lap] {
        let length: Double
        switch sport {
        case .run, .walk: length = 1000
        case .ride: length = 5000
        case .swim, .strength, .multisport, .yoga, .pilates, .dance, .other: return []
        }
        guard let first = line.points.first, let last = line.points.last, last.distance > length else { return [] }
        var laps: [Track.Lap] = []
        var start = first.time
        for from in stride(from: 0, to: last.distance, by: length) {
            let distance = min(length, last.distance - from)
            // A few metres past the last round number are not a lap.
            guard distance >= length / 20, let end = line.time(at: from + distance), end > start else { break }
            func mean(_ readings: [Reading]) -> Double? {
                let values = readings.lazy.filter { $0.time >= start && $0.time < end }.map(\.value)
                return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
            }
            laps.append(
                Track.Lap(
                    start: start, duration: end.timeIntervalSince(start), distance: distance,
                    averageHeartRate: mean(heartRate), averagePower: mean(power)))
            start = end
        }
        return laps
    }

    // MARK: - What some sources leave to whoever reads them

    /// Seconds in each of five zones, from half of the maximum heart rate up in steps of a tenth.
    public func zoneSeconds(maximumHeartRate: Double) -> [Double] {
        guard heartRate.count > 1 else { return [] }
        var zones = [0.0, 0, 0, 0, 0]
        for (reading, next) in zip(heartRate, heartRate.dropFirst()) {
            let zone = Int((reading.value / maximumHeartRate * 10).rounded(.down)) - 5
            guard zone >= 0 else { continue }
            // Longer than a minute without a reading is a pause or a loose strap.
            zones[min(zone, 4)] += min(next.time.timeIntervalSince(reading.time), 60)
        }
        return zones.contains { $0 > 0 } ? zones : []
    }

    /// Tanaka's formula, which fits adults of any age better than 220 minus age.
    public static func maximumHeartRate(bornOn birth: Date?, at date: Date) -> Double {
        let years = birth.map { date.timeIntervalSince($0) / (365.25 * 86_400) } ?? 35
        return 208 - 0.7 * min(max(years, 10), 100)
    }

    /// The fastest time over each distance in metres that was covered.
    public func fastestTimes(over distances: [Int]) -> [Int: Double] {
        let line = distanceLine
        var fastest: [Int: Double] = [:]
        for distance in distances { fastest[distance] = line.fastest(Double(distance)) }
        return fastest
    }

    /// Metres climbed. GPS altitude wavers, so a rise counts once it is more than that.
    public var climb: Double? {
        let altitudes = places.compactMap(\.altitude)
        guard var low = altitudes.first else { return nil }
        var (high, total) = (low, 0.0)
        let threshold = 4.0
        for altitude in altitudes {
            if altitude > high { high = altitude }
            if high - altitude > threshold {
                if high - low > threshold { total += high - low }
                (low, high) = (altitude, altitude)
            } else if altitude < low {
                (low, high) = (altitude, altitude)
            }
        }
        return high - low > threshold ? total + high - low : total
    }

    private var distanceLine: DistanceLine { stretches.isEmpty ? DistanceLine(places) : DistanceLine(stretches) }
}

/// The last reading before a moment, unless it is too old. Moments have to be asked for in order.
private struct Latest {
    private let readings: [Recording.Reading]
    private let limit: TimeInterval
    private var index = 0

    init(_ readings: [Recording.Reading], holding limit: TimeInterval) {
        self.readings = readings
        self.limit = limit
    }

    mutating func value(at time: Date) -> Double? {
        while index + 1 < readings.count, readings[index + 1].time <= time { index += 1 }
        guard index < readings.count, readings[index].time <= time,
            time.timeIntervalSince(readings[index].time) <= limit
        else { return nil }
        return readings[index].value
    }
}

/// Distance covered over time, straight between known points.
struct DistanceLine {
    struct Point {
        var time: Date
        var distance: Double
    }

    private(set) var points: [Point] = []
    var isEmpty: Bool { points.count < 2 }

    init(_ stretches: [Recording.Stretch]) {
        for stretch in stretches where stretch.distance > 0 {
            let last = points.last
            // Two sources can overlap by a moment. Time only goes forward.
            let start = max(stretch.start, last?.time ?? stretch.start)
            guard stretch.end > start else { continue }
            let distance = last?.distance ?? 0
            if last?.time != start { points.append(Point(time: start, distance: distance)) }
            points.append(Point(time: stretch.end, distance: distance + stretch.distance))
        }
    }

    init(_ places: [Recording.Place]) {
        var previous: Recording.Place?
        for place in places {
            if let last = points.last, let before = previous {
                guard place.time > last.time else { continue }
                points.append(Point(time: place.time, distance: last.distance + Self.metres(before, place)))
            } else {
                points.append(Point(time: place.time, distance: 0))
            }
            previous = place
        }
    }

    func distance(at time: Date) -> Double {
        let index = firstIndex { $0.time >= time }
        guard index > 0 else { return 0 }
        guard index < points.count else { return points.last?.distance ?? 0 }
        let (from, to) = (points[index - 1], points[index])
        let share = time.timeIntervalSince(from.time) / to.time.timeIntervalSince(from.time)
        return from.distance + (to.distance - from.distance) * share
    }

    /// When a distance was reached. Nil past the end.
    func time(at distance: Double) -> Date? {
        let index = firstIndex { $0.distance >= distance - 0.001 }
        guard index < points.count else { return nil }
        guard index > 0 else { return points[0].time }
        let (from, to) = (points[index - 1], points[index])
        let share = (distance - from.distance) / (to.distance - from.distance)
        return from.time.addingTimeInterval(to.time.timeIntervalSince(from.time) * min(share, 1))
    }

    /// Over half a minute, because single stretches are too short to measure well.
    func speed(at time: Date) -> Double? {
        guard !isEmpty else { return nil }
        let from = max(time.addingTimeInterval(-15), points[0].time)
        let to = min(time.addingTimeInterval(15), points[points.count - 1].time)
        let seconds = to.timeIntervalSince(from)
        return seconds > 0 ? (distance(at: to) - distance(at: from)) / seconds : nil
    }

    /// The best window starts or ends at a known point, since speed is constant in between.
    func fastest(_ length: Double) -> Double? {
        guard let total = points.last?.distance, total >= length else { return nil }
        var best = Double.infinity
        for point in points {
            // Standing still, a distance has many times. The one after the rest is what counts.
            if point.distance + length <= total, let end = time(at: point.distance + length) {
                best = min(best, end.timeIntervalSince(point.time))
            }
            if point.distance >= length {
                let start = leaving(point.distance - length)
                best = min(best, point.time.timeIntervalSince(start))
            }
        }
        return best.isFinite && best > 0 ? best : nil
    }

    /// The last moment at a distance.
    private func leaving(_ distance: Double) -> Date {
        let index = firstIndex { $0.distance > distance }
        guard index > 0, index < points.count else { return points[0].time }
        let (from, to) = (points[index - 1], points[index])
        let share = (distance - from.distance) / (to.distance - from.distance)
        return from.time.addingTimeInterval(to.time.timeIntervalSince(from.time) * share)
    }

    private func firstIndex(where matches: (Point) -> Bool) -> Int {
        var (low, high) = (0, points.count)
        while low < high {
            let middle = (low + high) / 2
            if matches(points[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }

    private static func metres(_ from: Recording.Place, _ to: Recording.Place) -> Double {
        let (lat1, lat2) = (from.latitude * .pi / 180, to.latitude * .pi / 180)
        let (dLat, dLon) = (lat2 - lat1, (to.longitude - from.longitude) * .pi / 180)
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * 6_371_000 * asin(min(1, a.squareRoot()))
    }
}
