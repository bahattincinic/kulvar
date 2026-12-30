import Foundation
import KulvarModel
import KulvarStats
import Testing

private func activity(_ id: Int64, _ date: String, km: Double, minutes: Double, _ typeKey: String = "running") -> Activity {
    let start = try! Date("\(date)T08:00:00Z", strategy: .iso8601)
    return Activity(
        id: id, name: "", typeKey: typeKey, start: start, localStart: start, duration: minutes * 60, distance: km * 1000)
}

@Suite struct RecapTests {
    private let activities = [
        activity(1, "2026-02-01", km: 10, minutes: 50), activity(2, "2026-02-01", km: 60, minutes: 120, "cycling"),
        activity(3, "2026-02-28", km: 21, minutes: 130), activity(4, "2026-01-15", km: 5, minutes: 30),
        activity(5, "2026-03-01", km: 42, minutes: 240),
    ]
    private let now = try! Date("2026-12-30T12:00:00Z", strategy: .iso8601)

    @Test func aMonthHasOneBarForEachDay() {
        let recap = Recap(activities, in: Period(.month, containing: activities[0].localStart), records: [], now: now)
        #expect(recap.bars.count == 28)
        #expect(recap.bars[0].count == 2 && recap.bars[27].distance == 21_000)
        #expect(recap.activeDays == 2)
        #expect(recap.comparison.current.count == 3 && recap.comparison.previous.count == 1)
        #expect(recap.lanes.map(\.sport) == [.run, .ride])
        #expect(recap.longest?.id == 3 && recap.farthest?.id == 2)
    }

    @Test func aYearHasOneBarForEachMonthAndKeepsItsRecords() {
        let records = Records(activities, entries: []).records
        let year = Recap(activities, in: Period(.year, containing: now), records: records, now: now)
        #expect(year.bars.map(\.count) == [1, 3, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        #expect(year.records.count == records.count)
        let february = Recap(activities, in: Period(.month, containing: activities[0].localStart), records: records, now: now)
        // The longest run came in March, so of the two sports only the ride's records are from February.
        #expect(!february.records.isEmpty && february.records.allSatisfy { $0.kind.sport == .ride })
    }

    @Test func anEmptyPeriodIsEmpty() {
        let recap = Recap(activities, in: Period(.week, containing: now), records: [], now: now)
        #expect(recap.bars.count == 7 && recap.lanes.isEmpty && recap.longest == nil && recap.activeDays == 0)
    }
}

@Suite struct RouteEndsTests {
    private func profile(_ metres: [Double]) -> TrackProfile {
        let samples = metres.enumerated().map { index, metres in
            Track.Sample(
                time: Date(timeIntervalSince1970: Double(index)), latitude: 41 + metres / 111_195, longitude: 29, distance: metres)
        }
        return TrackProfile(Track(samples: samples))
    }

    @Test func bothEndsAreCut() {
        let route = profile(Array(stride(from: 0, through: 2000, by: 100))).routeWithoutEnds()
        #expect(route.first!.distance > 300 && route.first!.distance <= 401)
        #expect(route.last!.distance < 1701 && route.last!.distance >= 1599)
    }

    @Test func aRouteThatStaysCloseShowsNothing() {
        #expect(profile([0, 100, 200, 250, 100, 0]).routeWithoutEnds().isEmpty)
    }
}
