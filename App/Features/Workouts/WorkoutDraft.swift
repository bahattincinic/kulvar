import Foundation
import KulvarWorkouts
import Observation
import SwiftUI

/// A workout while it is put together.
@MainActor @Observable
final class WorkoutDraft {
    let original: Workout
    var workout: Workout

    init(_ workout: Workout) {
        original = workout
        self.workout = workout
    }

    var hasChanged: Bool { workout != original }
    var isEmpty: Bool { workout.exercises.isEmpty && workout.blocks.allSatisfy(\.steps.isEmpty) && workout.route == nil }
    var defaultTitle: String { String(localized: workout.sport.title) }

    /// As it is to be saved: with a name, and without parts that have nothing in them.
    func finished() -> Workout {
        var workout = workout
        workout.title = workout.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if workout.title.isEmpty { workout.title = defaultTitle }
        workout.blocks.removeAll(where: \.steps.isEmpty)
        return workout
    }

    /// - Parameter weight: What was lifted the last time.
    func add(_ exercise: Exercise, weight: Double?) {
        workout.exercises.append(
            Workout.PlannedExercise(
                exercise: exercise.id, amount: exercise.isHeld ? .seconds(30) : .repetitions(10),
                weight: exercise.gear.hasWeight ? weight ?? 10 : nil))
    }

    func addStep(to block: Workout.Block.ID) {
        guard let index = workout.blocks.firstIndex(where: { $0.id == block }) else { return }
        let isSwim = workout.sport == .swim
        workout.blocks[index].steps.append(
            workout.blocks[index].steps.last?.kind == .work
                ? Workout.Step(isSwim ? .rest : .recovery, .time(isSwim ? 15 : 120)) : Workout.Step(.work, isSwim ? .distance(50) : .time(300)))
    }

    func addPart() {
        let work: Workout.Length = workout.sport == .swim ? .distance(100) : .time(300)
        let pause = workout.sport == .swim ? Workout.Step(.rest, .time(20)) : Workout.Step(.recovery, .time(120))
        // Before the cool-down, which people want to keep at the end.
        let end = workout.blocks.last?.steps.first?.kind == .coolDown ? workout.blocks.count - 1 : workout.blocks.count
        workout.blocks.insert(Workout.Block(repeats: 4, steps: [Workout.Step(.work, work), pause]), at: end)
    }

    func remove(_ step: Workout.Step.ID) {
        for index in workout.blocks.indices { workout.blocks[index].steps.removeAll { $0.id == step } }
    }

    private func place(_ step: Workout.Step.ID) -> (block: Int, step: Int)? {
        for (index, block) in workout.blocks.enumerated() {
            if let place = block.steps.firstIndex(where: { $0.id == step }) { return (index, place) }
        }
        return nil
    }

    /// The step can be gone while its page still slides away. It then shows what it was.
    func binding(_ step: Workout.Step.ID) -> Binding<Workout.Step>? {
        guard let first = place(step) else { return nil }
        let last = workout.blocks[first.block].steps[first.step]
        return Binding {
            self.place(step).map { self.workout.blocks[$0.block].steps[$0.step] } ?? last
        } set: { value in
            if let place = self.place(step) { self.workout.blocks[place.block].steps[place.step] = value }
        }
    }
}
