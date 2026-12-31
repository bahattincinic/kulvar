import Foundation
import KulvarModel

/// The days and weights of the demo athlete. Hard sessions show in the night after them.
struct DemoBody {
    let days: [DailyHealth]
    let weights: [BodyWeight]

    init(_ athlete: DemoAthlete) {
        guard let newest = athlete.activities.first else {
            (days, weights) = ([], [])
            return
        }
        // Today has a session, so its day is the newest one's.
        let today = Calendar.training.startOfDay(for: newest.localStart)
        var loads: [Date: Double] = [:]
        for activity in athlete.activities.prefix(500) {
            loads[Calendar.training.startOfDay(for: activity.localStart), default: 0] += activity.trainingLoad ?? 0
        }
        var days: [DailyHealth] = []
        var weights: [BodyWeight] = []
        for ago in (0..<364).reversed() {
            let day = today.addingTimeInterval(-Double(ago) * 86_400)
            var random = SplitMix64(seed: UInt64(day.timeIntervalSince1970 / 86_400) &+ 7)
            let load = loads[day.addingTimeInterval(-86_400)] ?? 0
            // The last days before today were short nights, so there is something to notice.
            let isShort = (1...5).contains(ago)
            let strain = min(load / 200, 1)
            let sleep = (7.4 + Double.random(in: -0.7...0.7, using: &random) - strain * 0.3 - (isShort ? 1.1 : 0)) * 3600
            let deep = sleep * Double.random(in: 0.15...0.22, using: &random)
            let rem = sleep * Double.random(in: 0.19...0.25, using: &random)
            let steps = Double.random(in: 6200...11_500, using: &random) + (loads[day] ?? 0) * 25
            days.append(
                DailyHealth(
                    day: day, sleep: sleep.rounded(), deepSleep: deep.rounded(), lightSleep: (sleep - deep - rem).rounded(),
                    remSleep: rem.rounded(),
                    variability: (62 + Double.random(in: -5...5, using: &random) - strain * 6 - (isShort ? 8 : 0)).rounded(),
                    restingHeartRate: (47 + Double.random(in: -1.4...1.4, using: &random) + strain * 2 + (isShort ? 2 : 0)).rounded(),
                    steps: (ago == 0 ? steps / 2 : steps).rounded()))
            if ago <= 120, ago.isMultiple(of: 3) || Double.random(in: 0..<1, using: &random) < 0.3 {
                let kilograms = 74.6 + Double(ago) * 0.026 + Double.random(in: -0.6...0.6, using: &random)
                weights.append(BodyWeight(day: day, kilograms: (kilograms * 10).rounded() / 10))
            }
        }
        (self.days, self.weights) = (days, weights)
    }
}
