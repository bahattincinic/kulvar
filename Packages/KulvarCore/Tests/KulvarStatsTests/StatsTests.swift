import Foundation
import KulvarModel
import KulvarStats
import Testing

private func day(_ text: String) -> Date { try! Date("\(text)T00:00:00Z", strategy: .iso8601) }

private func activity(_ date: String, km: Double, _ typeKey: String = "running") -> Activity {
    let start = day(date).addingTimeInterval(8 * 3600)
    return Activity(
        id: Int64(start.timeIntervalSince1970), name: "", typeKey: typeKey, start: start, localStart: start,
        duration: km * 300, distance: km * 1000)
}

@Suite struct TrainingStatsTests {
    @Test func weeksStartOnMondayAndCrossTheYear() {
        let week = Period(.week, containing: day("2027-01-02"))
        #expect(week.start == day("2026-12-28"))
        #expect(week.contains(day("2027-01-03")) && !week.contains(day("2027-01-04")))
    }

    @Test func volumeKeepsEmptyPeriodsAndSplitsSports() {
        let activities = [
            activity("2026-12-28", km: 10), activity("2026-12-29", km: 5),
            activity("2026-12-29", km: 40, "cycling"), activity("2026-12-10", km: 7),
            activity("2026-01-01", km: 99),
        ]
        let volume = TrainingStats.volume(activities, by: .week, last: 4, now: day("2026-12-29"))
        #expect(volume.periods.count == 4)
        #expect(volume.buckets.map(\.sport) == [.run, .run, .ride])
        #expect(volume.buckets.map(\.totals.distance) == [7000, 15_000, 40_000])
    }

    @Test func anUnfinishedWeekIsComparedWithTheSameDays() {
        let activities = [
            activity("2026-12-28", km: 12), activity("2026-12-21", km: 10), activity("2026-12-27", km: 30),
        ]
        let now = day("2026-12-29").addingTimeInterval(3600)
        let week = Period(.week, containing: now)
        let result = TrainingStats.compare(activities, week, with: week.shifted(by: -1), now: now)
        #expect(result.previous.distance == 10_000)
        #expect(abs(result.change(.distance)! - 0.2) < 1e-9)
        #expect(result.change(.elevation) == nil)
    }

    @Test func finishedPeriodsAreComparedWhole() {
        let activities = [activity("2025-12-31", km: 5), activity("2024-12-31", km: 4)]
        let year = Period(.year, containing: day("2025-06-01"))
        let result = TrainingStats.compare(activities, year, with: year.shifted(by: -1), now: day("2026-12-29"))
        #expect(result.current.distance == 5000 && result.previous.distance == 4000)
    }

    @Test func cumulativeStopsToday() {
        let year = Period(.year, containing: day("2026-01-01"))
        let points = TrainingStats.cumulative(
            [activity("2026-01-01", km: 3), activity("2026-01-03", km: 4)], metric: .distance, in: year,
            now: day("2026-01-04"))
        #expect(points.map(\.value) == [3000, 3000, 7000, 7000])
    }
}

@Suite struct TrackProfileTests {
    private let start = Date(timeIntervalSince1970: 1_760_000_000)

    @Test func findsASteadyGradient() throws {
        let track = Track(
            samples: (0..<600).map {
                .init(
                    time: start + Double($0), latitude: 41, longitude: 29, altitude: Double($0) * 0.15,
                    distance: Double($0) * 3)
            })
        let profile = TrackProfile(track)
        #expect(profile.hasRoute && profile.hasAltitude)
        let gradient = try #require(profile.point(atDistance: 900)?.gradient)
        #expect(abs(gradient - 0.05) < 0.002)
    }

    @Test func thinsLongTracksAndFindsPoints() {
        let track = Track(
            samples: (0..<10_000).map { .init(time: start + Double($0), distance: Double($0) * 2, heartRate: 140) })
        let profile = TrackProfile(track, maximumPoints: 500)
        #expect(profile.points.count == 500)
        #expect(profile.point(atDistance: 10_001)?.distance == 10_000)
        #expect(profile.point(atDistance: -5)?.id == 0)
        #expect(!profile.hasRoute && !profile.hasAltitude)
    }

    @Test func anEmptyTrackIsFine() { #expect(TrackProfile(Track()).points.isEmpty) }
}

@Suite struct CalendarWeekTests {
    @Test func placesActivitiesOnTheirDaysAndKeepsRestWeeks() {
        let activities = [
            activity("2026-12-29", km: 5), activity("2026-12-29", km: 40, "cycling"), activity("2026-12-13", km: 8),
        ]
        let weeks = CalendarWeek.weeks(activities, now: day("2026-12-30"))
        #expect(weeks.map(\.totals.count) == [2, 0, 0, 1])
        #expect(weeks[0].days[1].activities.count == 2)
        #expect(weeks[0].sports.map(\.sport) == [.run, .ride])
        #expect(weeks[3].days[6].activities.map(\.distance) == [8000], "Sunday closes the week")
    }

    @Test func aFixedCountDoesNotDependOnTheData() {
        #expect(CalendarWeek.weeks([], last: 2, now: day("2026-12-30")).count == 2)
        #expect(CalendarWeek.weeks([], now: day("2026-12-30")).count == 1)
    }
}
