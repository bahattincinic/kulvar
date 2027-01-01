import AppIntents
import Foundation
import KulvarModel
import KulvarStats
import Testing

@testable import Kulvar

/// What Siri, Shortcuts and Spotlight get from the app.
@MainActor @Suite struct IntentTests {
    private let device = TestDevice()
    /// Wednesday, 7 January 2026.
    private let now = Date(timeIntervalSince1970: 1_767_787_200)

    private func run(_ id: Int64, daysAgo: Double, metres: Double, type: String = "running") -> Activity {
        let start = now.addingTimeInterval(-daysAgo * 86_400)
        return Activity(
            id: id, name: "Session \(id)", typeKey: type, start: start, localStart: start, duration: 3900, distance: metres, averageSpeed: 3)
    }

    @Test func aSummaryCountsThePeriodAndTheSport() {
        let activities = [run(1, daysAgo: 1, metres: 10_000), run(2, daysAgo: 2, metres: 5_000), run(3, daysAgo: 0, metres: 40_000, type: "cycling")]
        let all = Answers.summary(activities, of: .thisWeek, sport: nil, now: now)
        #expect(all.contains("3") && all.contains(Format.kilometres(55_000)) && all.contains(Answers.time(3 * 3900)))
        let runs = Answers.summary(activities, of: .thisWeek, sport: .run, now: now)
        #expect(runs.contains("2") && runs.contains(Format.kilometres(15_000)))
        let empty = Answers.summary(activities, of: .lastWeek, sport: nil, now: now)
        #expect(!empty.contains("km"))
    }

    @Test func aRaceSaysWhatIsLeftToArrange() {
        let race = Race(title: "City Marathon", on: now.addingTimeInterval(10 * 86_400), kind: .marathon)
        #expect(Answers.next(race, now: now).contains("10"))
        var busy = race
        busy.tasks = [Race.Task(title: "Hotel"), Race.Task(title: "Shoes", isDone: true), Race.Task(title: "Gels")]
        #expect(Answers.next(busy, now: now).hasSuffix("2."))
    }

    @Test func aShortcutsFilterKeepsAllOrAny() {
        let activities = [run(1, daysAgo: 1, metres: 10_000), run(2, daysAgo: 2, metres: 5_000), run(3, daysAgo: 0, metres: 40_000, type: "cycling")]
        let conditions = [ActivityQuery.Condition { $0.sport == .run }, ActivityQuery.Condition { $0.distance > 8_000 }]
        #expect(ActivityQuery.select(activities, conditions, isAll: true).map(\.id) == [1])
        #expect(ActivityQuery.select(activities, conditions, isAll: false).map(\.id) == [1, 2, 3])
        #expect(ActivityQuery.select(activities, [], isAll: false).count == 3)
    }

    /// Every choice stands for something, now and after a sport or a screen is added.
    @Test func choicesMatchTheApp() {
        #expect(Set(SportChoice.allCases.map(\.sport)) == Set(Sport.allCases))
        #expect(SportChoice.allCases.allSatisfy { SportChoice($0.sport) == $0 })
        #expect(ScreenChoice.allCases.allSatisfy { $0.destination.rawValue == $0.rawValue })
    }

    /// Siri starts the app without a window.
    @Test func theTrainingIsOpenedWithoutAWindow() async throws {
        defer { device.cleanUp() }
        _ = try await device.connectedApp()
        let again = device.makeApp()
        try await again.opened()
        #expect(!again.training.activities.isEmpty)
        #expect(try await again.syncList() == 0)
    }

    @Test func withoutAnAccountItSaysSo() async {
        defer { device.cleanUp() }
        await #expect(throws: IntentFailure.notConnected) { try await device.makeApp().opened() }
    }

    @Test func spotlightFollowsTheAccount() async throws {
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        await app.search.finish()
        #expect(await device.search.activities == Set(app.training.activities.map { Int($0.id) }))
        app.personal.races.save(Race(title: "City Marathon", on: .now, kind: .marathon))
        await app.search.finish()
        #expect(await device.search.races == ["City Marathon"])

        let writes = await device.search.writes
        let again = device.makeApp()
        try await again.opened()
        await again.sync.finish()
        await again.search.finish()
        #expect(await device.search.writes == writes, "nothing changed, so nothing is written")

        try await again.sessions.disconnect()
        #expect(await device.search.activities.isEmpty)
    }

    /// The App Store refuses a build whose actions name Apple in what they say about themselves.
    @Test func noActionNamesApple() throws {
        let url = try #require(Bundle.main.url(forResource: "extract", withExtension: "actionsdata", subdirectory: "Metadata.appintents"))
        let metadata = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let texts = Self.texts(in: try #require(metadata["actions"]))
        #expect(texts.contains { $0.contains("activities") })
        #expect(texts.filter { $0.localizedCaseInsensitiveContains("apple") } == [])
    }

    /// Every text under "key", which is where titles and descriptions are.
    private static func texts(in value: Any) -> [String] {
        switch value {
        case let list as [Any]: list.flatMap(texts)
        case let parts as [String: Any]: parts.flatMap { name, part in (name == "key" ? [part as? String].compactMap(\.self) : []) + texts(in: part) }
        default: []
        }
    }
}
