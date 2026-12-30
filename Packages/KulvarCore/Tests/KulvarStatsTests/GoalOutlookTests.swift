import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct GoalOutlookTests {
    private func day(_ text: String) -> Date { ISO8601DateFormatter().date(from: text + "T12:00:00Z")! }
    private func run(_ date: String, _ metres: Double) -> Activity {
        Activity(
            id: Int64(day(date).timeIntervalSince1970), name: "", typeKey: "running", start: day(date), localStart: day(date),
            duration: 1, distance: metres)
    }

    @Test func saysWhereThePeriodIsHeading() throws {
        let goal = Goal(granularity: .month, metric: .distance, target: 100_000)
        let half = GoalProgress(goal, activities: [run("2026-04-10", 40_000)], now: Date(timeIntervalSince1970: day("2026-04-16").timeIntervalSince1970 - 43_200))
        #expect(abs(try #require(half.projected) - 80_000) < 1)
        #expect(!half.isOnPace)
        #expect(GoalProgress(goal, activities: [run("2026-04-01", 9000)], now: day("2026-04-02")).projected == nil)
        #expect(GoalProgress(goal, activities: [run("2026-04-10", 51_300)], now: day("2026-04-16")).isOnPace)
    }

    @Test func remembersHowEarlierPeriodsEnded() {
        let goal = Goal(granularity: .month, metric: .distance, target: 10_000)
        let runs = [run("2026-02-20", 12_000), run("2026-03-31", 9000), run("2026-04-02", 50_000)]
        let history = goal.history(runs, last: 6, now: day("2026-04-16"))
        #expect(history.map(\.isReached) == [true, false])
        #expect(goal.history([], last: 6, now: day("2026-04-16")).isEmpty)
    }
}
