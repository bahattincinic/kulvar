import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct ActivityFilterTests {
    private func activity(_ start: String, sport: String = "running", place: String? = nil) -> Activity {
        let date = try! Date("\(start):00Z", strategy: .iso8601)
        return Activity(
            id: 1, name: "Morning", typeKey: sport, start: date, localStart: date, duration: 60, distance: 0,
            elevationGain: 0, locationName: place)
    }

    @Test func aRangeHoldsBothItsDaysAndNothingAround() throws {
        let monday = activity("2026-12-28T00:00").localStart
        let tuesday = activity("2026-12-29T18:00").localStart
        for dates in [
            ActivityFilter.days(from: monday, through: tuesday), ActivityFilter.days(from: tuesday, through: monday),
        ] {
            let filter = ActivityFilter(dates: dates)
            #expect(!filter.matches(activity("2026-12-27T23:59")))
            #expect(filter.matches(activity("2026-12-28T00:00")))
            #expect(filter.matches(activity("2026-12-29T23:59")))
            #expect(!filter.matches(activity("2026-12-30T00:00")))
        }
    }

    @Test func everyPartHasToMatch() {
        let week = Period(.week, containing: activity("2026-12-30T10:00").localStart).interval
        let filter = ActivityFilter(sport: .run, dates: week, search: "uskudar")
        #expect(filter.matches(activity("2026-12-29T08:00", place: "Üsküdar")))
        #expect(!filter.matches(activity("2026-12-29T08:00", sport: "cycling", place: "Üsküdar")))
        #expect(!filter.matches(activity("2026-12-20T08:00", place: "Üsküdar")))
        #expect(!filter.matches(activity("2026-12-29T08:00", place: "Kadıköy")))
        #expect(ActivityFilter().matches(activity("2017-10-02T08:24")))
    }
}
