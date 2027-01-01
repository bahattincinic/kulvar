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

    /// The app may be older than the watch's file, or the other way round.
    @Test func opensAFileFromBeforeThereWasMore() throws {
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(digest())) as? [String: Any])
        for key in ["formHistory", "intensity", "streakStart", "longestStreak", "recovery", "weight"] { json[key] = nil }
        let old = try JSONDecoder().decode(TrainingDigest.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.formHistory == nil && old.recovery(now: now).isEmpty)
        #expect(old.rhythm(now: now).streak > 0)
    }

    /// The digest holds two years at most, a row of weeks can be longer.
    @Test func aLongRowOfWeeksIsCountedInFull() {
        let all = (0..<1200).map { day in
            let date = now.addingTimeInterval(Double(-day) * 86_400)
            return Activity(id: Int64(day), name: "", typeKey: "running", start: date, localStart: date, duration: 3600)
        }
        let digest = TrainingDigest(activities: all, goals: [], updated: now, language: "en", now: now)
        #expect(digest.activities.count < all.count)
        let expected = TrainingRhythm(all, now: now).streak
        #expect(digest.rhythm(now: now).streak == expected)
        #expect(digest.rhythm(now: now.addingTimeInterval(21 * 86_400)).streak == 0, "nothing for three weeks")
    }

    @Test func whatTheBodySaysIsAddedAndGrowsOld() throws {
        var digest = digest()
        #expect(digest.recovery == nil && digest.weight == nil)
        let today = Calendar.training.startOfDay(for: now)
        let days = (0..<20).map { DailyHealth(day: today.addingTimeInterval(Double(-$0) * 86_400), restingHeartRate: 50) }
        let weights = WeightTrend([BodyWeight(day: today, kilograms: 75)])
        digest.add(days: days, weights: weights, goal: WeightGoal(start: 77, startDay: today, target: 73), now: now)
        #expect(digest.recovery(now: now).map(\.measure) == [.restingHeartRate])
        #expect(digest.weight?.share == 0.5 && digest.weight?.left == 2)
        #expect(digest.recovery(now: now.addingTimeInterval(5 * 86_400)).isEmpty)
    }
}

@Test func aBusyAthletesDigestFitsOnTheWayToAWatch() throws {
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    let types = ["running", "cycling", "lap_swimming", "strength_training"]
    // Two sessions on every day of two years, with figures that do not repeat.
    let activities = (0..<1460).map { index in
        let start = now.addingTimeInterval(Double(index) * -43_200)
        let value = Double((index * 7919) % 10_007)
        return Activity(
            id: Int64(20_000_000_000 + index * 977), name: "Session", typeKey: types[index % 4], start: start,
            localStart: start, duration: 1800 + value * 0.731, movingDuration: 1700 + value * 0.713,
            distance: value * 4.137, elevationGain: value * 0.0917, averageSpeed: value * 0.00071,
            averageHeartRate: 110 + value * 0.0053, maxHeartRate: 150 + value * 0.0037, calories: value * 0.193)
    }
    let digest = TrainingDigest(activities: activities, goals: [], updated: now, language: "en", now: now)
    let packed = try digest.packed()
    #expect(packed.count < 200_000)
    #expect(try TrainingDigest(packed: packed) == digest)
}

/// What 0.9.1 left behind, and what a newer version may send.
@Suite struct OlderDigestTests {
    private func digest(sport: String) -> Data {
        Data(
            """
            {"activities":[{"id":1,"name":"","typeKey":"running","sport":"\(sport)","start":788400000,"localStart":788400000,
              "duration":60,"distance":200,"elevationGain":0,"heartRateZoneSeconds":[],"powerZoneSeconds":[],"isManual":false}],
             "goals":[],"races":[],"load":{"day":788400000,"fitness":1,"fatigue":2,"form":3},"updated":788400000,"language":"tr"}
            """.utf8)
    }

    @Test func isStillRead() throws {
        let read = try JSONDecoder().decode(TrainingDigest.self, from: digest(sport: "run"))
        #expect(read.activities.map(\.sport) == [.run])
    }

    @Test func anUnknownSportIsOther() throws {
        #expect(try JSONDecoder().decode(TrainingDigest.self, from: digest(sport: "curling")).activities.map(\.sport) == [.other])
    }
}
