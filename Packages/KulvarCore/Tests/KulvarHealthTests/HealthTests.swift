import Foundation
import KulvarHealth
import KulvarModel
import Testing

private let start = Date(timeIntervalSince1970: 1_790_000_000)

/// Ten metres every `seconds`, one stretch after another.
private func stretches(_ paces: [(count: Int, seconds: Double)]) -> [HealthRecording.Stretch] {
    var time = start
    return paces.flatMap { pace in
        (0..<pace.count).map { _ in
            defer { time += pace.seconds }
            return .init(start: time, end: time + pace.seconds, distance: 10)
        }
    }
}

private func readings(_ values: [Double], every seconds: Double) -> [HealthRecording.Reading] {
    values.enumerated().map { .init(time: start + Double($0.offset) * seconds, value: $0.element) }
}

@Test func theFastestKilometreIsFoundWhereverItIs() throws {
    // 1.5 km at 6:00, 1 km at 4:00, 0.5 km at 6:00.
    let recording = HealthRecording(stretches: stretches([(150, 3.6), (100, 2.4), (50, 3.6)]))
    let times = recording.fastestTimes(over: [1000, 5000])
    #expect(abs(try #require(times[1000]) - 240) < 0.01)
    #expect(times[5000] == nil)
}

@Test func aRestInsideADistanceCountsAndOneBeforeItDoesNot() throws {
    let first = stretches([(10, 5)])
    let second = stretches([(10, 5)]).map {
        HealthRecording.Stretch(start: $0.start + 100, end: $0.end + 100, distance: $0.distance)
    }
    let times = HealthRecording(stretches: first + second).fastestTimes(over: [100, 200])
    #expect(abs(try #require(times[100]) - 50) < 0.01)
    #expect(abs(try #require(times[200]) - 150) < 0.01)
}

@Test func heartRateIsSortedIntoZones() {
    // Of 200: below zone 1, zone 1, zone 3, above the maximum. The last reading has no length.
    let recording = HealthRecording(heartRate: readings([90, 105, 150, 210, 100], every: 10))
    #expect(recording.zoneSeconds(maximumHeartRate: 200) == [10, 0, 10, 0, 10])
    #expect(HealthRecording().zoneSeconds(maximumHeartRate: 200).isEmpty)
}

@Test func aPauseIsNotTimeInAZone() {
    let recording = HealthRecording(heartRate: readings([150, 150], every: 1800))
    #expect(recording.zoneSeconds(maximumHeartRate: 200) == [0, 0, 60, 0, 0])
}

@Test func smallWaversAreNotAClimb() {
    func climb(_ altitudes: [Double]) -> Double? {
        HealthRecording(places: altitudes.enumerated().map {
            .init(time: start + Double($0.offset), latitude: 0, longitude: 0, altitude: $0.element)
        }).climb
    }
    #expect(climb([100, 102, 99, 101, 100]) == 0)
    #expect(climb([100, 120, 119, 140, 100, 130]) == 70)
    #expect(climb([]) == nil)
}

@Test func readingsMeetOnOneTimeLine() throws {
    let recording = HealthRecording(
        places: (0..<600).map { .init(time: start + Double($0), latitude: 0, longitude: Double($0) * 0.00004, altitude: 10) },
        heartRate: readings(Array(repeating: 140, count: 60), every: 5))
    let track = try #require(recording.track(sport: .run))
    #expect(track.samples.count == 600)
    #expect(track.samples[100].heartRate == 140)
    // The heart rate stops after five minutes and is not carried on.
    #expect(track.samples[599].heartRate == nil)
    let distance = try #require(track.samples.last?.distance)
    #expect(abs(distance - 599 * 4.448) < 5)
    #expect(track.laps.count == 3)
    #expect(abs(track.laps[0].duration - 224.8) < 1)
}

@Test func aWorkoutWithoutARouteStillHasCharts() throws {
    let recording = HealthRecording(
        heartRate: readings(Array(repeating: 150, count: 100), every: 6), stretches: stretches([(200, 3)]))
    let track = try #require(recording.track(sport: .run))
    #expect(track.samples.allSatisfy { $0.latitude == nil })
    #expect(abs(try #require(track.samples[50].speed) - 10.0 / 3) < 0.01)
    #expect(HealthRecording().track(sport: .strength) == nil)
}

@Test func aWorkoutStaysOnTheDayItWasDone() {
    let workout = HealthWorkout(
        id: UUID(), typeKey: "running", start: start, end: start + 60, duration: 60, secondsFromGMT: 3 * 3600)
    #expect(workout.activity(name: "Run").localStart == start + 3 * 3600)
    #expect(workout.activityID >= 0)
}
