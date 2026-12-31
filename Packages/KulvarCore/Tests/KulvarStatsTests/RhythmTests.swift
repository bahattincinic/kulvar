import Foundation
import KulvarModel
import Testing

@testable import KulvarStats

/// A Wednesday.
private let now = Period(.week, containing: Date(timeIntervalSince1970: 1_790_000_000)).start.addingTimeInterval(2.5 * 86_400)

private func session(_ daysAgo: Double, _ type: String = "running", zones: [Double] = []) -> Activity {
    let start = now.addingTimeInterval(-daysAgo * 86_400)
    return Activity(
        id: Int64(daysAgo * 100), name: "", typeKey: type, start: start, localStart: start, duration: 3600, heartRateZoneSeconds: zones)
}

@Suite struct RhythmTests {
    @Test func aRunningWeekDoesNotEndTheRow() {
        // The three weeks before this one, and nothing yet in this one.
        let before = [session(3), session(10), session(17)]
        #expect(TrainingRhythm(before, now: now).streak == 3)
        #expect(TrainingRhythm(before + [session(0.1)], now: now).streak == 4)
    }

    @Test func aWeekWithoutTrainingEndsTheRow() {
        let rhythm = TrainingRhythm([session(10), session(17), session(24), session(38)], now: now)
        #expect(rhythm.streak == 0)
        #expect(rhythm.longest == 3)
        #expect(TrainingRhythm([session(3), session(17), session(24)], now: now).streak == 1)
    }

    @Test func twoSessionsOnADayAreOneTrainingDay() {
        let rhythm = TrainingRhythm([session(3), session(3.1), session(4), session(10)], last: 4, now: now)
        #expect(rhythm.weeks.map(\.days) == [0, 1, 2, 0])
        #expect(rhythm.average == 1.5, "the weeks before the first session do not count")
    }

    @Test func nothingIsNoRow() {
        let rhythm = TrainingRhythm([], now: now)
        #expect(rhythm.streak == 0 && rhythm.longest == 0 && rhythm.average == nil && rhythm.weeks.count == 12)
    }

    @Test func timeIsSpreadOverThreeEfforts() {
        let intensity = Intensity(
            [
                session(1, zones: [600, 1800, 300, 200, 100]), session(2, "cycling"), session(3, "strength_training", zones: [900, 0, 0, 0, 0]),
                session(40, zones: [0, 0, 0, 0, 3600]),
            ], in: Intensity.fourWeeks(until: now))
        #expect(intensity.easy == 2400 && intensity.moderate == 300 && intensity.hard == 300)
        #expect(intensity.easyShare == 0.8)
        #expect(intensity.sessions == 2 && intensity.measured == 1)
        #expect(Intensity([session(1)], in: Intensity.fourWeeks(until: now)).easyShare == nil)
    }
}
