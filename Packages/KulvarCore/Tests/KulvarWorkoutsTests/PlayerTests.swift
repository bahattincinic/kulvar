import Foundation
import Testing

@testable import KulvarWorkouts

struct PlayerTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func tick(_ player: inout Player, _ now: Date) -> Bool { player.tick(now: now) }

    @Test func setsAndRestsTakeTurnsAndEndWithASet() {
        let squat = Workout.PlannedExercise(exercise: "a", sets: 2, weight: 60, rest: 90)
        let plank = Workout.PlannedExercise(exercise: "b", sets: 1, amount: .seconds(40), rest: 60)
        var player = Player(Workout(title: "", sport: .strength, exercises: [squat, plank]), now: start)
        #expect(player.items == [.set(squat, number: 1), .rest(90), .set(squat, number: 2), .rest(90), .set(plank, number: 1)])
        #expect(player.timeLeft(at: start) == nil)
        player.advance(now: start)
        #expect(player.timeLeft(at: start + 30) == 60)
        #expect(player.next == .set(squat, number: 2))
        #expect(tick(&player, start + 89) == false)
        #expect(tick(&player, start + 90) == true)
        #expect(player.current == .set(squat, number: 2))
        #expect(player.progress == (1, 3))
        player.advance(now: start)
        player.goBack(now: start)
        #expect(player.current == .set(squat, number: 2))
        for _ in 0..<3 { player.advance(now: start) }
        #expect(player.isOver)
        #expect(player.current == nil)
        player.advance(now: start)
        #expect(player.progress == (3, 3))
    }

    @Test func aPausedClockKeepsItsTime() {
        var player = Player(Workout(title: "", sport: .strength, exercises: [.init(exercise: "a", amount: .seconds(30))]), now: start)
        player.togglePause(now: start + 10)
        #expect(player.timeLeft(at: start + 500) == 20)
        #expect(tick(&player, start + 500) == false)
        player.addTime(15)
        player.togglePause(now: start + 500)
        #expect(player.timeLeft(at: start + 510) == 25)
    }

    @Test func roundsOfASwimAreWrittenOut() {
        let drill = Workout.Step(.work, .distance(50), drill: "fist")
        let swim = Workout(title: "", sport: .swim, blocks: [.init(repeats: 2, steps: [drill, .init(.rest, .time(15))])])
        let player = Player(swim, now: start)
        #expect(player.items == [.step(drill, round: 1, rounds: 2), .rest(15), .step(drill, round: 2, rounds: 2)])
        #expect(Player(Workout(title: "", sport: .swim)).isOver)
    }
}
