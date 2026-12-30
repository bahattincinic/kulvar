import Foundation
import Testing

@testable import KulvarWorkouts

struct MotionTests {
    /// Joints that jump between two frames show as a flicker, and a round that does not close shows as a jerk.
    private func largestStep(_ motion: Motion) -> Double {
        let frames = 240
        func joints(_ index: Int) -> [Vector] {
            let body = motion.skeleton(at: Double(index) / Double(frames))
            return [body.head, body.pelvis] + [body.left, body.right].flatMap { [$0.elbow, $0.wrist, $0.knee, $0.ankle] }
        }
        var last = joints(0), largest = 0.0
        for index in 1...(motion.isLoop ? frames : frames - 1) {
            let next = joints(index)
            for (a, b) in zip(last, next) { largest = max(largest, (b - a).length) }
            last = next
        }
        return largest * Double(frames) / motion.seconds
    }

    @Test func everyDrillHasAMotionOfItsOwn() {
        #expect(DrillLibrary.all.filter { SwimMotions[$0.id] == nil }.map(\.id) == [])
        #expect(Set(SwimMotions.all.keys).subtracting(DrillLibrary.all.map(\.id)) == [])
    }

    @Test func swimmersMoveSmoothly() {
        let fast = SwimMotions.all.mapValues(largestStep).filter { !($0.value < 14) }
        #expect(fast.isEmpty, "metres per second: \(fast)")
    }

    @Test(arguments: StrengthPattern.allCases) func liftersMoveSmoothly(pattern: StrengthPattern) {
        for load in [Load.none, .bar, .dumbbells, .cable] {
            for arms in [StrengthPattern.Arms.both, .single, .alternating] {
                #expect(largestStep(pattern.motion(with: load, isSeated: true, arms: arms)) < 9)
            }
        }
    }

    @Test func exercisesFindTheirMovement() {
        func movement(_ name: String) -> Movement? { ExerciseLibrary.all.first { $0.name == name }?.movement }
        #expect(movement("Barbell full squat") == Movement(pattern: .squat, load: .bar))
        #expect(movement("Dumbbell alternate seated hammer curl") == Movement(pattern: .hammerCurl, load: .dumbbells, isSeated: true, arms: .alternating))
        #expect(movement("Dumbbell one arm bent-over row") == Movement(pattern: .bentRow, load: .dumbbells, arms: .single))
        #expect(movement("Cable rope high pulley overhead tricep extension")?.pattern == .overheadExtension)
        #expect(movement("Kettlebell pistol squat")?.pattern == .squat)
        #expect(movement("Side plank hip adduction") == nil)
        #expect(movement("Hamstring stretch") == nil)
        let drawn = ExerciseLibrary.all.count { $0.movement != nil }
        #expect(drawn > 930, "\(drawn)")
    }

    @Test func everyExerciseLightsUpAMuscle() {
        #expect(ExerciseLibrary.all.filter { $0.muscles.isEmpty && $0.part != "cardio" && $0.part != "neck" }.map(\.name) == [])
    }
}
