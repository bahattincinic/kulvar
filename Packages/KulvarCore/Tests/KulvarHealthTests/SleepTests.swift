import Foundation
import KulvarHealth
import KulvarModel
import Testing

private let zone = TimeZone(secondsFromGMT: 3 * 3600)!
/// Real time of a wall-clock hour, counted from the midnight that starts 21 September.
private func at(_ hour: Double) -> Date { Calendar.trainingDay("2026-09-21")!.addingTimeInterval((hour - 3) * 3600) }

@Test func aNightBelongsToTheDayItEndsOn() throws {
    let nights = SleepStretch.nights(
        [
            .init(start: at(-0.5), end: at(1), phase: .light, source: "watch"), .init(start: at(1), end: at(2), phase: .deep, source: "watch"),
            .init(start: at(2.5), end: at(6), phase: .rem, source: "watch"), .init(start: at(23), end: at(30), phase: .light, source: "watch"),
        ], in: zone)
    #expect(nights.map { Calendar.trainingDay($0.day) } == ["2026-09-21", "2026-09-22"])
    #expect(nights[0].sleep == 21_600.0)
    #expect(nights[0].deepSleep == 3600 && nights[0].remSleep == 3.5 * 3600)
}

@Test func twoAppsDoNotAddUp() {
    let nights = SleepStretch.nights(
        [
            .init(start: at(0), end: at(8), phase: .unknown, source: "phone"), .init(start: at(0), end: at(4), phase: .light, source: "watch"),
            // The same stretch once more, as after restoring a phone.
            .init(start: at(0), end: at(4), phase: .light, source: "watch"), .init(start: at(4), end: at(7), phase: .deep, source: "watch"),
        ], in: zone)
    #expect(nights.map(\.sleep) == [7 * 3600])
    let plain = SleepStretch.nights([.init(start: at(0), end: at(8), phase: .unknown, source: "phone")], in: zone)
    #expect(plain.first?.sleep == 8 * 3600 && plain.first?.deepSleep == nil)
}
