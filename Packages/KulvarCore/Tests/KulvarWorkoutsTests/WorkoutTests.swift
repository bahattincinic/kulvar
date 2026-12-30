import Foundation
import KulvarModel
import Testing

@testable import KulvarWorkouts

private let intervals = Workout(
    title: "5 x 3 min & more", sport: .ride, note: "Stay seated",
    blocks: [
        .init(steps: [.init(.warmUp, .time(600), .power(0.5, 0.75))]),
        .init(repeats: 5, steps: [.init(.work, .time(180), .power(1.1, 1.1)), .init(.recovery, .time(120), .power(0.5, 0.5))]),
        .init(steps: [.init(.coolDown, .time(300), .power(0.4, 0.6), note: "Easy \"spin\"")]),
    ])

@Suite struct WorkoutTests {
    @Test func repeatsAreWrittenOutAndCounted() {
        #expect(intervals.allSteps.count == 12)
        #expect(intervals.duration(for: Athlete()) == 600 + 5 * 300 + 300)
    }

    @Test func paceTurnsDistanceIntoTime() {
        let run = Workout(title: "", sport: .run, blocks: [.init(steps: [.init(.work, .distance(1000), .speed(4, 4))])])
        #expect(run.duration(for: Athlete()) == 250)
    }

    @Test func zwoComesBackTheSame() throws {
        let data = try #require(ZWO.data(for: intervals, athlete: Athlete()))
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("<IntervalsT Repeat=\"5\" OnDuration=\"180\" OffDuration=\"120\" OnPower=\"1.1\" OffPower=\"0.5\"/>"))
        #expect(text.contains("PowerLow=\"0.6\" PowerHigh=\"0.4\""))
        let back = try WorkoutFiles.workout(from: data, name: "x.zwo")
        #expect(back.title == intervals.title)
        #expect(back.note == intervals.note)
        #expect(back.sport == .ride)
        #expect(back.allSteps.map(\.length) == intervals.allSteps.map(\.length))
        #expect(back.allSteps.map(\.target) == intervals.allSteps.map(\.target))
        #expect(back.allSteps.last?.note == "Easy \"spin\"")
    }

    @Test func zwoKnowsNoSwims() {
        #expect(ZWO.data(for: Workout(title: "", sport: .swim, blocks: intervals.blocks), athlete: Athlete()) == nil)
    }

    @Test func fitComesBackTheSame() throws {
        let data = try #require(WorkoutFIT.data(for: intervals))
        let back = try WorkoutFiles.workout(from: data, name: "x.fit")
        #expect(back.title == intervals.title)
        #expect(back.blocks.map(\.repeats) == [1, 5, 1])
        #expect(back.allSteps.map(\.kind) == intervals.allSteps.map(\.kind))
        #expect(back.allSteps.map(\.target) == intervals.allSteps.map(\.target))
    }

    @Test func aSwimKeepsItsPoolAndDrillInFIT() throws {
        let swim = Workout(
            title: "Yüzme çalışması, uzun bir başlıkla birlikte", sport: .swim,
            blocks: [.init(repeats: 8, steps: [.init(.work, .distance(50), drill: "fist"), .init(.rest, .time(15))])],
            poolLength: 25)
        let data = try #require(WorkoutFIT.data(for: swim))
        let back = try #require(WorkoutFIT.workout(from: data))
        #expect(back.sport == .swim)
        #expect(back.poolLength == 25)
        #expect(swim.title.hasPrefix(back.title) && !back.title.isEmpty)
        #expect(back.blocks[0].steps[0].note == "Fist swimming")
        #expect(back.blocks[0].steps[1].length == .time(15))
    }

    @Test func heartRateAndPaceSurviveFIT() throws {
        let run = Workout(
            title: "Run", sport: .run,
            blocks: [.init(steps: [.init(.work, .distance(1000), .speed(3.5, 4)), .init(.work, .open, .heartRate(140, 155))])])
        let data = try #require(WorkoutFIT.data(for: run))
        let back = try #require(WorkoutFIT.workout(from: data))
        #expect(back.allSteps.map(\.target) == [.speed(3.5, 4), .heartRate(140, 155)])
        #expect(back.allSteps.map(\.length) == [.distance(1000), .open])
    }

    @Test func aGPXRouteKeepsHeightsAndNearbyNotes() throws {
        let gpx = """
            <?xml version="1.0"?><gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1">
            <wpt lat="0.0101" lon="0"><name>Gel</name></wpt><wpt lat="5" lon="5"><name>Far away</name></wpt>
            <trk><name>Loop</name><type>cycling</type><trkseg>
            <trkpt lat="0" lon="0"><ele>10</ele></trkpt><trkpt lat="0.01" lon="0"><ele>20.5</ele></trkpt>
            <trkpt lat="0.01" lon="0"/><trkpt lat="0.02" lon="0"/></trkseg></trk></gpx>
            """
        let workout = try WorkoutFiles.workout(from: Data(gpx.utf8), name: "a.gpx")
        let route = try #require(workout.route)
        #expect(workout.title == "Loop" && workout.sport == .ride)
        #expect(route.points.map(\.altitude) == [10, 20.5, nil])
        #expect(abs(route.length - 2224) < 2)
        #expect(route.notes.map(\.text) == ["Gel"])
    }

    @Test func otherFilesAreRefused() {
        #expect(throws: WorkoutFiles.Failure.unknown) { try WorkoutFiles.workout(from: Data("hello".utf8), name: "a.txt") }
        #expect(throws: WorkoutFiles.Failure.unknown) { try WorkoutFiles.workout(from: Data("<html></html>".utf8), name: "a.gpx") }
        #expect(throws: WorkoutFiles.Failure.empty) { try WorkoutFiles.workout(from: Data("<gpx></gpx>".utf8), name: "a.gpx") }
    }

    @Test func ownFilesOpenAsACopy() throws {
        let back = try WorkoutFiles.workout(from: WorkoutFiles.data(for: intervals), name: "a.kulvarworkout")
        #expect(back.id != intervals.id)
        #expect(back.blocks == intervals.blocks)
    }
}

@Suite struct LibraryTests {
    @Test func everyDrillIsCompleteInBothLanguages() {
        #expect(DrillLibrary.all.count == 64)
        for drill in DrillLibrary.all {
            #expect(drill.steps.en.count == drill.steps.tr.count && drill.steps.en.count >= 3, "\(drill.id)")
            #expect(!drill.aim.tr.isEmpty && !drill.watch.tr.isEmpty && (1...3).contains(drill.level), "\(drill.id)")
        }
    }

    @Test func everyExerciseHasTurkishSteps() {
        #expect(ExerciseLibrary.all.count == 1324)
        #expect(ExerciseLibrary.all.allSatisfy { !$0.steps.tr.isEmpty && !$0.steps.en.isEmpty })
    }

    @Test func searchNeedsEveryWord() {
        let found = ExerciseLibrary.search("squat barbell")
        #expect(found.count > 5)
        #expect(found.allSatisfy { $0.name.lowercased().contains("squat") })
    }
}
