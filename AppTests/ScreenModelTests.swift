import Foundation
import KulvarModel
import KulvarStats
import KulvarWorkouts
import Testing

@testable import Kulvar

@MainActor @Suite struct ScreenModelTests {
    private func activity(_ id: Int64) -> Activity {
        Activity(id: id, name: "", typeKey: "running", start: .now, localStart: .now, duration: 60)
    }

    private func track(_ rate: Double) -> Track {
        Track(samples: (0..<3).map { Track.Sample(time: Date(timeIntervalSince1970: Double($0)), heartRate: rate, power: 200) })
    }

    /// The first activity takes long, and the person is at the second by the time it is there.
    @Test func aSlowAnswerDoesNotReplaceANewerOne() async {
        let model = ActivityDetailModel()
        let lookup = ActivityDetailModel.Lookup { activity in
            if activity.id == 1 { try? await Task.sleep(for: .milliseconds(300)) }
            return self.track(Double(activity.id))
        } readings: { _ in
            Readings()
        } powerBests: { _ in
            [:]
        }
        async let first: Void = model.load(activity(1), from: lookup)
        try? await Task.sleep(for: .milliseconds(50))
        await model.load(activity(2), from: lookup)
        #expect(model.loaded?.track.samples.first?.heartRate == 2)
        await first
        #expect(model.loaded?.track.samples.first?.heartRate == 2)
    }

    @Test func aDownloadThatWasEndedCanBeTriedAgain() async {
        let model = ActivityDetailModel()
        await model.load(
            activity(1),
            from: .init { _ in
                throw URLError(.cancelled)
            } readings: { _ in
                Readings()
            } powerBests: { _ in
                [:]
            })
        #expect(!model.isLoading)
        await model.load(
            activity(1),
            from: .init { _ in
                nil
            } readings: { _ in
                Readings()
            } powerBests: { _ in
                [:]
            })
        if case .noFile = model.content {} else { Issue.record("still shows something else") }
    }

    @Test func aWorkoutIsPutTogether() throws {
        let draft = WorkoutDraft(Workout(title: " ", sport: .swim, blocks: [Workout.Block(steps: [Workout.Step(.coolDown, .distance(200))])]))
        #expect(!draft.hasChanged)
        draft.addPart()
        #expect(draft.workout.blocks.count == 2 && draft.workout.blocks[0].repeats == 4, "before the cool-down")
        let step = draft.workout.blocks[0].steps[0]
        let binding = try #require(draft.binding(step.id))
        // It still means the same step after the parts changed places.
        draft.workout.blocks.swapAt(0, 1)
        binding.wrappedValue.note = "Easy"
        #expect(draft.workout.blocks[1].steps[0].note == "Easy")
        draft.remove(step.id)
        #expect(binding.wrappedValue.note == step.note, "its page shows what it was while it slides away")
        draft.workout.blocks.append(Workout.Block(steps: []))
        let finished = draft.finished()
        #expect(finished.title == draft.defaultTitle && finished.blocks.count == 2)
    }

    @Test func aSessionKeepsWhatWasLifted() {
        let device = TestDevice()
        defer { device.cleanUp() }
        let workouts = WorkoutStore(device.place)
        workouts.load(demo: false)
        let squat = Workout.PlannedExercise(exercise: "squat", sets: 2, amount: .repetitions(8), weight: 50)
        let play = PlayerModel(Workout(title: "A", sport: .strength, exercises: [squat]))
        #expect(play.load(squat, in: workouts) == .init(weight: 50, repetitions: 8))
        play.change(squat, in: workouts) { $0.weight = 55 }
        play.done(in: workouts)
        #expect(workouts.used("squat")?.weight == 55 && play.isResting)
        // The next time begins with the weight of this one.
        #expect(PlayerModel(play.workout).load(squat, in: workouts).weight == 55)
    }

    @Test func aRouteKeepsItsSpeedAndGetsAName() {
        let points = (0..<20).map { Route.Point(latitude: 41 + Double($0) * 0.001, longitude: 29, altitude: 10) }
        var route = Route(points: points, terrain: .road)
        route.speed = 7
        let planner = RoutePlannerModel(Workout(title: "", sport: .run, route: route))
        #expect(planner.canSave)
        planner.openLoops()
        planner.searchAgain()
        #expect(!planner.canSave && planner.loops?.turn == 1 && planner.loops?.isLooking == true)
        planner.loops = nil
        let finished = planner.finished()
        #expect(finished?.sport == .ride && finished?.route?.speed == 7 && finished?.title == planner.defaultTitle)
    }
}
