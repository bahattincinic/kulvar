import Foundation
import KulvarModel

/// Heights along a route at even steps, with what they mean: climb, single hills, and time.
public struct RouteProfile: Equatable, Sendable {
    public struct Sample: Equatable, Sendable {
        public var distance: Double
        public var altitude: Double
        /// Rise over run, so 0.08 is 8%.
        public var gradient: Double
    }

    public struct Climb: Equatable, Sendable {
        public var start: Double
        public var length: Double
        public var gain: Double
        /// "HC" or "1" to "4", for rides.
        public var category: String?
        public var gradient: Double { gain / length }
    }

    public var length: Double
    /// Empty when heights are missing.
    public var samples: [Sample] = []
    public var gain = 0.0
    public var loss = 0.0

    /// Less than this is the noise of the height model, not effort.
    private static let noise = 3.0

    public init(_ route: Route) {
        let distances = route.distances
        length = distances.last ?? 0
        guard route.points.count > 1, length > 1, route.points.allSatisfy({ $0.altitude != nil }) else { return }
        let count = max(2, min(800, Int((length / 20).rounded(.up))))
        let step = length / Double(count)
        let raw = (0...count).map { route.points.point(at: Double($0) * step, distances).altitude ?? 0 }
        // The window shrinks at the ends, so that the heights of start and finish stay.
        let width = Int((40 / step).rounded())
        let heights = raw.indices.map { index in
            let reach = min(width, index, count - index)
            return raw[index - reach...index + reach].reduce(0, +) / Double(2 * reach + 1)
        }
        let span = max(1, Int((50 / step).rounded()))
        samples = heights.indices.map { index in
            let (from, to) = (max(0, index - span), min(count, index + span))
            return Sample(
                distance: Double(index) * step, altitude: heights[index],
                gradient: (heights[to] - heights[from]) / (Double(to - from) * step))
        }
        var level = heights[0]
        for height in heights where abs(height - level) >= Self.noise {
            if height > level { gain += height - level } else { loss += level - height }
            level = height
        }
    }

    public func climbs(isRide: Bool) -> [Climb] {
        let rule = isRide ? (gain: 25.0, length: 400.0, flat: 1000.0) : (gain: 15.0, length: 200.0, flat: 500.0)
        var climbs: [Climb] = []
        func close(_ from: Int, _ to: Int) {
            // Cut the gentle run-in, so that a climb starts where the work starts.
            var from = from
            while from < to {
                var ahead = from
                while ahead < to, samples[ahead].distance - samples[from].distance < 200 { ahead += 1 }
                let run = samples[ahead].distance - samples[from].distance
                if run > 0, (samples[ahead].altitude - samples[from].altitude) / run >= 0.02 { break }
                from += 1
            }
            let length = samples[to].distance - samples[from].distance
            let gain = samples[to].altitude - samples[from].altitude
            guard gain >= rule.gain, length >= rule.length, gain / length >= 0.03 else { return }
            // Metres times percent, the usual rule for the categories of climbs.
            let score = gain * 100
            let category = [(80_000.0, "HC"), (64_000, "1"), (32_000, "2"), (16_000, "3"), (8_000, "4")].first { score >= $0.0 }?.1
            climbs.append(Climb(start: samples[from].distance, length: length, gain: gain, category: isRide ? category : nil))
        }
        var (low, high) = (0, 0)
        for index in samples.indices.dropFirst() {
            let here = samples[index]
            if here.altitude > samples[high].altitude {
                high = index
                continue
            }
            let gained = samples[high].altitude - samples[low].altitude
            let isOver = samples[high].altitude - here.altitude > max(10, gained * 0.2) || here.distance - samples[high].distance > rule.flat
            if here.altitude <= samples[low].altitude || isOver {
                if high > low { close(low, high) }
                (low, high) = (index, index)
            }
        }
        if high > low { close(low, high) }
        return climbs
    }

    /// Seconds from the start at each sample, for someone who does `speed` metres per second on the flat.
    /// A single total when there are no heights.
    public func times(speed: Double, terrain: Route.Terrain) -> [Double] {
        guard samples.count > 1 else { return [length / speed] }
        var times = [0.0]
        for (last, next) in zip(samples, samples.dropFirst()) {
            let pace = Self.speed(speed, on: (last.gradient + next.gradient) / 2, terrain: terrain)
            times.append(times[times.count - 1] + (next.distance - last.distance) / pace)
        }
        return times
    }

    public func duration(speed: Double, terrain: Route.Terrain) -> Double { times(speed: speed, terrain: terrain).last ?? 0 }

    static func speed(_ flat: Double, on gradient: Double, terrain: Route.Terrain) -> Double {
        terrain.isRide ? rideSpeed(flat, on: gradient, terrain: terrain) : flat / runFactor(gradient)
    }

    /// How much slower a runner is for the same effort. The energy cost of slopes is from Minetti et al. (2002).
    /// The gain downhill is capped, because nobody runs as fast as that curve promises.
    static func runFactor(_ gradient: Double) -> Double {
        let i = max(-0.45, min(0.45, gradient))
        let cost = 155.4 * pow(i, 5) - 30.4 * pow(i, 4) - 43.3 * pow(i, 3) + 46.3 * pow(i, 2) + 19.5 * i + 3.6
        return max(0.88, cost / 3.6)
    }

    /// The speed at the power that gives `flat` on level ground, for 83 kg of rider, bike and kit.
    private static func rideSpeed(_ flat: Double, on gradient: Double, terrain: Route.Terrain) -> Double {
        let (rolling, drag, top) =
            switch terrain {
            case .gravel: (0.01, 0.4, 42.0)
            case .mountain: (0.016, 0.45, 32.0)
            default: (0.005, 0.34, 55.0)
            }
        func power(_ speed: Double, _ slope: Double) -> Double { (83 * 9.81 * (rolling + slope) + 0.6 * drag * speed * speed) * speed }
        let target = power(flat, 0)
        // Below this you are walking the bike.
        var (low, high) = (1.1, max(top / 3.6, flat))
        if power(low, gradient) >= target { return low }
        if power(high, gradient) <= target { return high }
        for _ in 0..<30 {
            let middle = (low + high) / 2
            if power(middle, gradient) < target { low = middle } else { high = middle }
        }
        return low
    }
}

extension Route {
    /// The route as if it had been done at `speed` on the flat, so that everything that shows a recording can show it.
    public func track(speed: Double) -> Track {
        let profile = RouteProfile(self)
        let times = profile.times(speed: speed, terrain: terrain ?? .run)
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var index = 0
        return Track(
            samples: zip(points, distances).map { point, distance in
                while index + 1 < profile.samples.count, profile.samples[index + 1].distance <= distance { index += 1 }
                let seconds = times.count > 1 ? times[index] : distance / speed
                return Track.Sample(
                    time: start + seconds, latitude: point.latitude, longitude: point.longitude, altitude: point.altitude, distance: distance)
            })
    }

    /// For watches, bike computers and other apps. Notes become waypoints.
    public func gpx(name: String, sport: Sport, most: Int = .max) -> Data {
        func escape(_ text: String) -> String {
            text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;")
        }
        func number(_ value: Double, _ digits: Int) -> String { String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value) }
        let distances = distances
        var text = """
            <?xml version="1.0" encoding="UTF-8"?>
            <gpx version="1.1" creator="Kulvar" xmlns="http://www.topografix.com/GPX/1/1">
            <metadata><name>\(escape(name))</name></metadata>

            """
        for note in notes where !points.isEmpty {
            let place = points.point(at: note.distance, distances)
            text += "<wpt lat=\"\(number(place.latitude, 6))\" lon=\"\(number(place.longitude, 6))\"><name>\(escape(note.text))</name></wpt>\n"
        }
        text += "<trk><name>\(escape(name))</name><type>\(sport == .ride ? "cycling" : "running")</type><trkseg>\n"
        for point in points.simplified(to: most) {
            text += "<trkpt lat=\"\(number(point.latitude, 6))\" lon=\"\(number(point.longitude, 6))\">"
            if let altitude = point.altitude { text += "<ele>\(number(altitude, 1))</ele>" }
            text += "</trkpt>\n"
        }
        return Data((text + "</trkseg></trk>\n</gpx>\n").utf8)
    }
}
