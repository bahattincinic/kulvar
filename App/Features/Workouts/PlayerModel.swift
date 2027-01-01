import Foundation
import KulvarWorkouts
import Observation

/// A session that is being done: where it is, and what is lifted.
@MainActor @Observable
final class PlayerModel {
    struct Load: Equatable {
        var weight: Double?
        var repetitions: Int?
    }

    let workout: Workout
    var player: Player
    /// Counts how often the clock ran out.
    private(set) var rang = 0
    /// What is lifted now, by exercise. It starts from the last time.
    private var loads: [String: Load] = [:]

    init(_ workout: Workout) {
        self.workout = workout
        player = Player(workout)
    }

    var isResting: Bool { if case .rest = player.current { true } else { false } }
    /// While resting, the figure already shows what comes next.
    var shown: Player.Item? { isResting ? player.next : player.current }

    func load(_ planned: Workout.PlannedExercise, in workouts: WorkoutStore) -> Load {
        if let load = loads[planned.exercise] { return load }
        let used = workouts.used(planned.exercise)
        // The plan says how often, the last time says how heavy.
        if case .repetitions(let count) = planned.amount { return Load(weight: used?.weight ?? planned.weight, repetitions: count) }
        return Load(weight: used?.weight ?? planned.weight)
    }

    func change(_ planned: Workout.PlannedExercise, in workouts: WorkoutStore, _ change: (inout Load) -> Void) {
        var load = load(planned, in: workouts)
        change(&load)
        loads[planned.exercise] = load
    }

    func done(in workouts: WorkoutStore, now: Date = .now) {
        if case .set(let planned, _) = player.current {
            let load = load(planned, in: workouts)
            workouts.use(planned.exercise, weight: load.weight, repetitions: load.repetitions)
        }
        player.advance(now: now)
    }

    /// Waits for the clock to run out, says so, and goes on.
    func ring(in workouts: WorkoutStore, sound: () -> Void) async {
        guard let end = player.end else { return }
        try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
        guard !Task.isCancelled else { return }
        if !isResting, case .set(let planned, _) = player.current {
            workouts.use(planned.exercise, weight: load(planned, in: workouts).weight, repetitions: nil)
        }
        if player.tick(now: .now) {
            rang += 1
            sound()
        }
    }
}
