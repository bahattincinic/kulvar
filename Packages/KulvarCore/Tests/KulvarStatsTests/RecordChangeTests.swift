import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct RecordChangeTests {
    private func activity(_ id: Int64, _ sport: String, year: Int, distance: Double) -> Activity {
        let day = Calendar.training.date(from: DateComponents(year: year, month: 5, day: 1))!
        return Activity(id: id, name: "", typeKey: sport, start: day, localStart: day, duration: 3600, distance: distance)
    }

    @Test func fasterAndLongerAreBothBetter() throws {
        let runs = [
            activity(1, "running", year: 2025, distance: 10_000), activity(2, "running", year: 2026, distance: 8000),
        ]
        let five = RecordKind(.run, .time(over: 5000))
        let records = Records(
            runs, entries: [.init(kind: five, activityID: 1, value: 1450), .init(kind: five, activityID: 2, value: 1365)]
        ).records
        let time = try #require(records.first { $0.kind == five })
        let time2026 = try #require(time.change(in: 2026, since: 2025))
        #expect(time2026.isBetter == true)
        #expect(time2026.difference == 85)
        let time2025 = try #require(time.change(in: 2025, since: 2026))
        #expect(time2025.isBetter == false)
        #expect(time2025.difference == 85)
        #expect(time.change(in: 2026, since: 2024) == nil)
        let distance = try #require(records.first { $0.kind == RecordKind(.run, .distance) })
        let distance2026 = try #require(distance.change(in: 2026, since: 2025))
        #expect(distance2026.isBetter == false)
        #expect(distance2026.difference == 2000)
    }
}
