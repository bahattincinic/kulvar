import Foundation

/// The second-by-second content of an activity, read from its FIT file.
public struct Track: Equatable, Sendable {
    public var samples: [Sample]
    public var laps: [Lap]
    public var lengths: [PoolLength]

    public init(samples: [Sample] = [], laps: [Lap] = [], lengths: [PoolLength] = []) {
        self.samples = samples
        self.laps = laps
        self.lengths = lengths
    }

    public struct Sample: Equatable, Sendable {
        public var time: Date
        public var latitude: Double?
        public var longitude: Double?
        public var altitude: Double?
        public var distance: Double?
        public var speed: Double?
        public var heartRate: Double?
        public var cadence: Double?
        public var power: Double?

        public init(
            time: Date, latitude: Double? = nil, longitude: Double? = nil, altitude: Double? = nil,
            distance: Double? = nil, speed: Double? = nil, heartRate: Double? = nil,
            cadence: Double? = nil, power: Double? = nil
        ) {
            self.time = time
            self.latitude = latitude
            self.longitude = longitude
            self.altitude = altitude
            self.distance = distance
            self.speed = speed
            self.heartRate = heartRate
            self.cadence = cadence
            self.power = power
        }
    }

    public struct Lap: Equatable, Sendable {
        public var start: Date
        public var duration: Double
        public var distance: Double
        public var averageHeartRate: Double?
        public var averagePower: Double?
        public var ascent: Double?

        public init(
            start: Date, duration: Double, distance: Double, averageHeartRate: Double? = nil,
            averagePower: Double? = nil, ascent: Double? = nil
        ) {
            self.start = start
            self.duration = duration
            self.distance = distance
            self.averageHeartRate = averageHeartRate
            self.averagePower = averagePower
            self.ascent = ascent
        }

        public var speed: Double? { duration > 0 && distance > 0 ? distance / duration : nil }
    }

    /// One swum length of a pool. Rests are left out.
    public struct PoolLength: Equatable, Sendable {
        public var start: Date
        public var duration: Double
        public var strokes: Int?

        public init(start: Date, duration: Double, strokes: Int? = nil) {
            self.start = start
            self.duration = duration
            self.strokes = strokes
        }
    }
}
