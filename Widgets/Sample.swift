import Foundation
import KulvarModel
import KulvarStats

extension TrainingDigest {
    /// An invented athlete, for the widget gallery before there is any data.
    static let sample: TrainingDigest = {
        let now = Calendar.trainingNow()
        // Seconds, metres and climb of a week's sessions, by weekday.
        let week: [(day: Int, type: String, duration: Double, distance: Double, climb: Double)] = [
            (0, "lap_swimming", 2200, 2000, 0), (1, "running", 2500, 8700, 60), (3, "running", 3100, 9600, 80),
            (4, "strength_training", 2500, 0, 0), (5, "cycling", 7400, 48_000, 700), (6, "running", 5400, 17_000, 150),
        ]
        let today = Calendar.training.startOfDay(for: now)
        let activities = (0..<700).flatMap { ago -> [Activity] in
            let date = today.addingTimeInterval(Double(-ago) * 86_400)
            let weekday = (Calendar.training.component(.weekday, from: date) + 5) % 7
            // A little less last year, so that the comparison has something to say.
            let scale = ago > 365 ? 0.85 : 1.0
            return week.filter { $0.day == weekday }.map {
                Activity(
                    id: Int64(ago), name: "", typeKey: $0.type, start: date, localStart: date, duration: $0.duration * scale,
                    distance: $0.distance * scale, elevationGain: $0.climb * scale, averageHeartRate: 142)
            }
        }
        var digest = TrainingDigest(
            activities: activities,
            goals: [
                Goal(granularity: .week, metric: .duration, target: 6 * 3600),
                Goal(granularity: .year, metric: .distance, sport: .run, target: 2_000_000),
            ], races: [Race(title: "Riverside Marathon", on: today.addingTimeInterval(47 * 86_400), kind: .marathon)],
            updated: .now, language: Bundle.main.preferredLocalizations.first ?? "en", now: now)
        #if os(watchOS)
            let days = (0..<35).map { ago in
                let wave = sin(Double(ago) * 1.7)
                return DailyHealth(
                    day: today.addingTimeInterval(Double(-ago) * 86_400), sleep: (ago == 0 ? 6.1 : 7.4 + wave * 0.4) * 3600,
                    variability: (58 + wave * 4).rounded(), restingHeartRate: (48 + wave * 1.5).rounded(), steps: (9400 + wave * 1800).rounded())
            }
            let weights = (0..<30).map {
                BodyWeight(day: today.addingTimeInterval(Double(-$0) * 86_400), kilograms: 74.6 + Double($0) * 0.04)
            }
            digest.add(
                days: days, weights: WeightTrend(weights),
                goal: WeightGoal(start: 77.6, startDay: today.addingTimeInterval(-112 * 86_400), target: 73), now: now)
            digest.intensity = Intensity(easy: 45_500, moderate: 14_300, hard: 8100, sessions: 19, measured: 18)
        #endif
        return digest
    }()
}
