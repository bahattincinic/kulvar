import Foundation
import KulvarHealth
import Testing

private let start = Date(timeIntervalSince1970: 1_790_000_000)

@Test func aWorkoutStaysOnTheDayItWasDone() {
    let workout = HealthWorkout(
        id: UUID(), typeKey: "running", start: start, end: start + 60, duration: 60, secondsFromGMT: 3 * 3600)
    #expect(workout.activity(name: "Run").localStart == start + 3 * 3600)
    #expect(workout.activityID >= 0)
}
