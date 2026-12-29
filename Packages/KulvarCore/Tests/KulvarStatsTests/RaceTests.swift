import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct RaceTests {
    /// 21 September 2026, 14:13.
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func race(_ days: Double, _ kind: Race.Kind = .marathon) -> Race {
        Race(title: "\(Int(days))", on: now.addingTimeInterval(days * 86_400), kind: kind)
    }

    @Test func countsWholeDays() {
        #expect(race(0).daysLeft(now: now) == 0)
        let tomorrow = Race(title: "", on: now.addingTimeInterval(10 * 3600), kind: .marathon)
        #expect(tomorrow.daysLeft(now: now) == 1)
        #expect(race(40).daysLeft(now: now) == 40)
        #expect(race(-1).daysLeft(now: now) == -1)
    }

    @Test func splitsAroundToday() {
        let races = [race(30), race(-20), race(0), race(-3), race(5)]
        #expect(races.upcoming(now: now).map(\.title) == ["0", "5", "30"])
        #expect(races.past(now: now).map(\.title) == ["-3", "-20"])
    }

    @Test func findsItsRecording() {
        func activity(_ id: Int64, _ type: String, _ date: Date, _ duration: Double) -> Activity {
            Activity(id: id, name: "", typeKey: type, start: date, localStart: date, duration: duration)
        }
        let activities = [
            activity(1, "running", now, 600), activity(2, "running", now.addingTimeInterval(3600), 9000),
            activity(3, "cycling", now, 20_000), activity(4, "running", now.addingTimeInterval(86_400), 10_000),
        ]
        #expect(race(0).result(in: activities)?.id == 2)
        #expect(race(0, .openWater).result(in: activities) == nil)
        #expect(race(0, .other).result(in: activities)?.id == 3)
    }
}
