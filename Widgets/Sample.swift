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
                    distance: $0.distance * scale, elevationGain: $0.climb * scale)
            }
        }
        return TrainingDigest(
            activities: activities,
            goals: [
                Goal(granularity: .week, metric: .duration, target: 6 * 3600),
                Goal(granularity: .year, metric: .distance, sport: .run, target: 2_000_000),
            ], races: [Race(title: "Riverside Marathon", on: today.addingTimeInterval(47 * 86_400), kind: .marathon)],
            updated: .now, language: Bundle.main.preferredLocalizations.first ?? "en", now: now)
    }()
}
