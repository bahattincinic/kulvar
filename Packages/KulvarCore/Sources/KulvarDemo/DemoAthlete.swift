import Foundation
import KulvarModel

/// An invented triathlete with about two and a half years of training. The same day always gives the same
/// activities, so tests and screenshots are stable.
struct DemoAthlete: Sendable {
    let activities: [Activity]

    init(now: Date) {
        let calendar = Calendar.training
        let today = calendar.startOfDay(for: now)
        var activities: [Activity] = []
        for daysAgo in 0..<900 {
            let day = calendar.date(byAdding: .day, value: -daysAgo, to: today)!
            let number = Int(day.timeIntervalSince1970 / 86_400)
            var random = SplitMix64(seed: UInt64(number))
            let weekday = (calendar.component(.weekday, from: day) + 5) % 7
            // The long run on Sunday is never skipped: the demo's past race was on one.
            if Double.random(in: 0..<1, using: &random) < 0.16, daysAgo > 0, weekday != 6 { continue }
            let season = 1 + 0.22 * sin(Double(calendar.component(.dayOfYear, from: day)) / 365 * 2 * .pi - 1.2)
            let growth = 1.12 - Double(daysAgo) / 900 * 0.3
            let scale = season * growth * Double.random(in: 0.88...1.12, using: &random)
            let plan = Self.week[weekday]
            // Today's session is early enough to be over whenever the app is opened.
            // Today's session is over by now, whatever time it is. Before that hour it began a little after midnight.
            let latest = max((now.timeIntervalSince(today) / 3600 - 2).rounded(.down), 1.0 / 60)
            let start = day.addingTimeInterval((daysAgo == 0 ? min(plan.hour, latest) : plan.hour) * 3600)
            activities.append(plan.activity(id: Int64(number) * 10, start: start, scale: scale, using: &random))
        }
        // A yoga course that ended long ago: a sport to look back on, with nothing in the last months.
        for week in 30..<40 {
            let day = calendar.date(byAdding: .day, value: -7 * week, to: today)!
            var random = SplitMix64(seed: UInt64(week))
            let plan = Plan(name: "Yoga", typeKey: "yoga", hour: 20, distance: 0, speed: 0)
            let id = Int64(day.timeIntervalSince1970 / 86_400) * 10 + 5
            activities.append(plan.activity(id: id, start: day.addingTimeInterval(20 * 3600), scale: 1, using: &random))
        }
        self.activities = activities.sorted { $0.localStart > $1.localStart }
    }

    /// Monday first.
    private static let week = [
        Plan(name: "Pool intervals", typeKey: "lap_swimming", hour: 7, distance: 2600, speed: 0.92),
        Plan(name: "Central Park tempo", typeKey: "running", hour: 6.5, distance: 9500, speed: 3.45),
        Plan(name: "Indoor threshold", typeKey: "virtual_ride", hour: 19, distance: 34_000, speed: 9.4),
        Plan(name: "Central Park easy", typeKey: "running", hour: 6.75, distance: 11_300, speed: 3.05),
        Plan(name: "Strength", typeKey: "strength_training", hour: 18, distance: 0, speed: 0),
        Plan(name: "Sella Ronda", typeKey: "cycling", hour: 8, distance: 61_000, speed: 6.6),
        Plan(name: "Long run", typeKey: "running", hour: 8.5, distance: 18_500, speed: 3.0),
    ]

    private struct Plan {
        var name: String
        var typeKey: String
        var hour: Double
        var distance: Double
        var speed: Double

        func activity(id: Int64, start: Date, scale: Double, using random: inout SplitMix64) -> Activity {
            let sport = Sport(garminTypeKey: typeKey)
            var distance = distance * scale
            if sport == .swim { distance = (distance / 25).rounded() * 25 }
            let speed = speed * Double.random(in: 0.96...1.05, using: &random)
            let duration = distance > 0 ? distance / speed : 2700 * scale
            let route = DemoAthlete.route(for: typeKey)
            let heartRate = Double.random(in: 134...152, using: &random).rounded()
            let zones = [0.12, 0.38, 0.29, 0.16, 0.05].map { $0 * duration }
            return Activity(
                id: id, name: name, typeKey: typeKey, start: start, localStart: start, duration: duration,
                movingDuration: duration, distance: distance,
                elevationGain: (route?.climbPerMetre ?? 0) * distance,
                averageSpeed: distance > 0 ? speed : nil, averageHeartRate: heartRate,
                maxHeartRate: heartRate + 24, averagePower: sport == .ride ? (190 * scale).rounded() : nil,
                normalizedPower: sport == .ride ? (208 * scale).rounded() : nil,
                calories: (duration / 60 * 11).rounded(), trainingLoad: (duration / 40).rounded(),
                heartRateZoneSeconds: zones,
                powerZoneSeconds: sport == .ride ? [0.2, 0.31, 0.19, 0.16, 0.09, 0.04, 0.01].map { $0 * duration } : [],
                locationName: route == nil ? nil : "Demo")
        }
    }

    static func route(for typeKey: String) -> DemoRoute? {
        switch typeKey {
        case "running": .centralPark
        case "cycling": .sellaRonda
        default: nil
        }
    }

    func track(for activity: Activity) -> Track {
        let start = activity.start
        if activity.sport == .swim {
            let count = Int(activity.distance / 25)
            let each = activity.duration / Double(max(count, 1))
            return Track(
                samples: samples(for: activity),
                laps: laps(for: activity, every: 400),
                lengths: (0..<count).map {
                    .init(start: start + Double($0) * each, duration: each, strokes: 14 + $0 % 4)
                })
        }
        let samples = samples(for: activity)
        return Track(
            samples: samples,
            laps: activity.distance > 0 ? laps(in: samples, every: activity.sport == .ride ? 5000 : 1000) : [])
    }

    private func samples(for activity: Activity) -> [Track.Sample] {
        let route = Self.route(for: activity.typeKey)
        let step = 4.0
        let count = Int(activity.duration / step)
        // Slower uphill, faster downhill, then scaled so the distance comes out right.
        let raw = (0...count).map { index -> Double in
            guard let route else { return 1 }
            let guess = activity.distance * Double(index) / Double(max(count, 1))
            let push = 1 + 0.05 * sin(Double(index) / 17) + 0.03 * sin(Double(index) / 5.3)
            return push / (1 + max(-0.45, min(route.gradient(at: guess) * 6, 1.5)))
        }
        let factor = raw.reduce(0, +)
        var distance = 0.0
        return raw.enumerated().map { index, weight in
            let speed = activity.distance * weight / factor / step
            let effort = 1.15 - weight * 0.15
            let wave = sin(Double(index) / 23) * 4
            let warmUp = min(1, 0.72 + Double(index) * step / 1500)
            let place = route?.point(at: distance)
            defer { distance += speed * step }
            // A little livelier uphill, a little more tired towards the end.
            let isRun = activity.sport == .run
            let tired = Double(index) / Double(max(count, 1))
            let stride = isRun ? speed / 2.82 : nil
            let bounce = 8.6 + wave * 0.12 + tired * 0.7
            let cadence: Double? = isRun ? 84 + (speed - 3) * 5 + wave * 0.3 : activity.sport == .ride ? 86 - (weight < 0.6 ? 14 : 0) + wave : nil
            return Track.Sample(
                time: activity.start + Double(index) * step, latitude: place?.latitude,
                longitude: place?.longitude, altitude: place?.altitude,
                distance: activity.distance > 0 ? distance : nil,
                speed: activity.distance > 0 ? speed : nil,
                heartRate: activity.averageHeartRate.map { ($0 * effort * warmUp + wave).rounded() },
                cadence: cadence.map { max(0, $0) },
                power: activity.averagePower.map { max(0, $0 * effort * Self.surge(at: index) + wave * 6).rounded() },
                strideLength: stride,
                groundContact: isRun ? 246 - (speed - 3) * 30 + tired * 9 + wave : nil,
                contactBalance: isRun ? 0.496 + wave * 0.0012 : nil, verticalOscillation: isRun ? bounce : nil,
                verticalRatio: stride.map { bounce / 100 / max($0, 0.4) })
        }
    }

    /// Sprints, short attacks and one longer push, so the power curve has a shape.
    private static func surge(at index: Int) -> Double {
        if (100..<103).contains(index % 450) { return 3.4 }
        if (300..<315).contains(index % 700) { return 1.8 }
        return (500..<575).contains(index % 1100) ? 1.35 : 1
    }

    /// Cut from the samples, so a lap's figures match its stretch of the charts.
    private func laps(in samples: [Track.Sample], every length: Double) -> [Track.Lap] {
        var laps: [Track.Lap] = []
        var first = 0
        for index in samples.indices.dropFirst() {
            let (from, to) = (samples[first], samples[index])
            let distance = (to.distance ?? 0) - (from.distance ?? 0)
            guard distance >= length || index == samples.count - 1 else { continue }
            let lap = samples[first..<index]
            func mean(_ value: KeyPath<Track.Sample, Double?>) -> Double? {
                let known = lap.compactMap { $0[keyPath: value] }
                return known.isEmpty ? nil : (known.reduce(0, +) / Double(known.count)).rounded()
            }
            laps.append(
                Track.Lap(
                    start: from.time, duration: to.time.timeIntervalSince(from.time), distance: distance,
                    averageHeartRate: mean(\.heartRate), averagePower: mean(\.power)))
            first = index
        }
        return laps
    }

    /// Even laps for the pool.
    private func laps(for activity: Activity, every length: Double) -> [Track.Lap] {
        let pace = activity.duration / activity.distance
        return stride(from: 0, to: activity.distance, by: length).enumerated().map { index, from in
            let distance = min(length, activity.distance - from)
            let variation = 1 + 0.03 * sin(Double(index) * 1.7)
            return Track.Lap(
                start: activity.start + from * pace, duration: distance * pace * variation, distance: distance,
                averageHeartRate: activity.averageHeartRate.map { ($0 + Double(index % 5) - 2).rounded() })
        }
    }
}

struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
