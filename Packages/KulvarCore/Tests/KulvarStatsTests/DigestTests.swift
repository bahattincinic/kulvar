import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct DigestTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func activities(until end: Date) -> [Activity] {
        (0..<500).map { day in
            let date = end.addingTimeInterval(Double(-day) * 86_400)
            return Activity(
                id: Int64(day), name: "Home loop", typeKey: "running", start: date, localStart: date, duration: 3600,
                distance: 10_000, trainingLoad: 80, locationName: "Town")
        }
    }

    private func digest() -> TrainingDigest {
        TrainingDigest(activities: activities(until: now), goals: [], updated: now, language: "en", now: now)
    }

    @Test func leavesOutNamesPlacesAndOldActivities() throws {
        let text = String(decoding: try JSONEncoder().encode(digest()), as: UTF8.self)
        #expect(!text.contains("Home loop") && !text.contains("Town"))
        let first = try #require(digest().activities.map(\.localStart).min())
        #expect(Calendar.training.component(.year, from: first) >= Calendar.training.component(.year, from: now) - 1)
    }

    /// Drawn later, form must be what the app itself would show that day.
    @Test(arguments: [0, 1, 5, 30]) func formKeepsMovingWithoutTheApp(days: Int) throws {
        let later = now.addingTimeInterval(Double(days) * 86_400)
        let all = activities(until: now)
        let expected = try #require(Fitness.days(all, load: TrainingLoad(all), now: later).last)
        let shown = try #require(digest().form(now: later))
        #expect(shown.date == expected.date)
        #expect(abs(shown.form - expected.form) < 1e-6 && abs(shown.fitness - expected.fitness) < 1e-6)
    }

    @Test func survivesBeingSaved() throws {
        let digest = digest()
        #expect(try JSONDecoder().decode(TrainingDigest.self, from: JSONEncoder().encode(digest)) == digest)
    }
}
