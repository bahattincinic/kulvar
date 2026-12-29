import Foundation
import KulvarModel

/// Best average power for a range of durations: how hard, for how long.
public enum PowerCurve {
    /// Seconds, matching the durations Garmin reports for past activities.
    public static let durations = [1, 5, 10, 30, 60, 120, 300, 600, 1200, 1800, 3600, 7200]

    public static func bests(of track: Track) -> [Int: Double] {
        guard let start = track.samples.first?.time, let end = track.samples.last?.time else { return [:] }
        let length = Int(end.timeIntervalSince(start)) + 1
        // Over two days is a broken clock, not a workout.
        guard length > 1, length < 172_800, track.samples.contains(where: { $0.power != nil }) else { return [:] }

        // One value per second. Short gaps hold the last reading; longer ones are a stop, so zero.
        var sums = [0.0]
        sums.reserveCapacity(length + 1)
        var index = 0
        for second in 0..<length {
            let now = start.addingTimeInterval(Double(second))
            while index + 1 < track.samples.count, track.samples[index + 1].time <= now { index += 1 }
            let sample = track.samples[index]
            let power = now.timeIntervalSince(sample.time) < 10 ? sample.power ?? 0 : 0
            sums.append(sums[second] + power)
        }
        var bests: [Int: Double] = [:]
        for duration in durations where duration <= length {
            bests[duration] = (0...(length - duration)).lazy.map { sums[$0 + duration] - sums[$0] }.max()! / Double(duration)
        }
        return bests
    }
}

/// How much more heart rate the same output cost in the second half than in the first.
public enum AerobicDrift {
    /// Shorter efforts end before drift says anything.
    static let minimumDuration = 40.0 * 60

    /// 0.05 means 5 % less power, or speed on foot, per heartbeat. Nil when it cannot be judged.
    public static func value(of track: Track, sport: Sport) -> Double? {
        guard sport == .run || sport == .ride, let start = track.samples.first?.time,
            let end = track.samples.last?.time, end.timeIntervalSince(start) >= minimumDuration
        else { return nil }
        let output: KeyPath<Track.Sample, Double?> = sport == .ride ? \.power : \.speed
        let middle = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
        func efficiency(_ samples: some Sequence<Track.Sample>) -> Double? {
            var (work, beats) = (0.0, 0.0)
            for sample in samples {
                // Stops say nothing about effort.
                guard let value = sample[keyPath: output], value > 0, let rate = sample.heartRate, rate > 0 else { continue }
                work += value
                beats += rate
            }
            return beats > 0 ? work / beats : nil
        }
        guard let first = efficiency(track.samples.lazy.filter { $0.time < middle }), first > 0,
            let second = efficiency(track.samples.lazy.filter { $0.time >= middle })
        else { return nil }
        return 1 - second / first
    }
}
