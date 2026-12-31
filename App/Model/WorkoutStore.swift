import Foundation
import KulvarDemo
import KulvarModel
import KulvarWorkouts
import Observation

/// The workouts someone put together, and the weights they last used. A file of their own, so they stay when the
/// source of the training changes and the activities are deleted.
@MainActor @Observable
final class WorkoutStore {
    struct Used: Codable, Equatable {
        var weight: Double?
        var repetitions: Int?
        var day: Date
    }

    private struct Contents: Codable {
        var workouts: [Workout] = []
        /// By the ID of the exercise.
        var used: [String: Used] = [:]
        var athlete = Athlete()
    }

    private var contents = Contents()
    private var isDemo = false
    /// Finds the way for routes. The demo has roads of its own and asks no server.
    private(set) var finder = RouteFinder()
    /// Set when the file could not be written, until the next time it can.
    private(set) var failedToSave = false
    /// The file could not be read, so what is missing was not deleted.
    @ObservationIgnored var wasBroken = false
    @ObservationIgnored var onChange: () -> Void = {}

    /// Newest first.
    var all: [Workout] { contents.workouts.sorted { $0.changed > $1.changed } }
    var athlete: Athlete {
        get { contents.athlete }
        set {
            contents.athlete = newValue
            store()
        }
    }

    subscript(id: Workout.ID) -> Workout? { contents.workouts.first { $0.id == id } }
    func used(_ exercise: String) -> Used? { contents.used[exercise] }

    private static let file = SavedFile(name: "Workouts.json")

    func load(demo: Bool) {
        isDemo = demo
        // Pictures for the website show real roads.
        let isInvented = demo && !ProcessInfo.processInfo.arguments.contains("-real-roads")
        finder = isInvented ? RouteFinder(transport: DemoRoads(), isPaced: false) : RouteFinder()
        if demo {
            contents = Contents(workouts: Workout.demo, used: Self.demoUsed, athlete: Athlete(ftp: 240))
        } else {
            contents = Self.file.read(Contents.self, isBroken: &wasBroken) ?? Contents()
        }
    }

    func save(_ workout: Workout) {
        var workout = workout
        workout.changed = .now
        if let index = contents.workouts.firstIndex(where: { $0.id == workout.id }) {
            contents.workouts[index] = workout
        } else {
            contents.workouts.append(workout)
        }
        store()
    }

    func remove(_ id: Workout.ID) {
        contents.workouts.removeAll { $0.id == id }
        store()
    }

    var allUsed: [String: Used] { contents.used }

    /// Takes over many changes at once, with the times they were made.
    func update(saving workouts: [Workout], removing ids: Set<Workout.ID>, used: [String: Used], forgetting exercises: Set<String>) {
        contents.workouts.removeAll { workout in ids.contains(workout.id) || workouts.contains { $0.id == workout.id } }
        contents.workouts += workouts
        for exercise in exercises { contents.used[exercise] = nil }
        contents.used.merge(used) { $1 }
        store()
    }

    func use(_ exercise: String, weight: Double?, repetitions: Int?) {
        contents.used[exercise] = Used(weight: weight, repetitions: repetitions, day: .now)
        store()
    }

    private func store() {
        defer { onChange() }
        if !isDemo { failedToSave = !Self.file.write(contents) }
    }
}

extension WorkoutStore {
    fileprivate static let demoUsed: [String: Used] = [
        id("Barbell full squat"): Used(weight: 62.5, repetitions: 8, day: .now.addingTimeInterval(-4 * 86_400)),
        id("Barbell bench press"): Used(weight: 45, repetitions: 10, day: .now.addingTimeInterval(-4 * 86_400)),
    ]

    fileprivate static func id(_ name: String) -> String { ExerciseLibrary.all.first { $0.name == name }?.id ?? "" }
}

extension Workout {
    @MainActor fileprivate static var demo: [Workout] {
        func exercise(_ name: String, _ sets: Int, _ amount: Amount, _ weight: Double? = nil, rest: Double = 90) -> PlannedExercise {
            PlannedExercise(exercise: WorkoutStore.id(name), sets: sets, amount: amount, weight: weight, rest: rest)
        }
        func ago(_ hours: Double) -> Date { .now.addingTimeInterval(-hours * 3600) }
        return [
            Workout(
                title: String(localized: "Full body strength"), sport: .strength,
                exercises: [
                    exercise("Barbell full squat", 3, .repetitions(8), 60, rest: 120),
                    exercise("Barbell bench press", 3, .repetitions(10), 45),
                    exercise("Dumbbell bent over row", 3, .repetitions(12), 16),
                    exercise("Barbell romanian deadlift", 3, .repetitions(10), 50, rest: 120),
                    exercise("Weighted front plank", 3, .seconds(40), rest: 45),
                ], changed: ago(1)),
            Workout(
                title: String(localized: "Technique and speed"), sport: .swim,
                blocks: [
                    Block(steps: [Step(.warmUp, .distance(300))]),
                    Block(repeats: 4, steps: [Step(.work, .distance(50), drill: "catch-up"), Step(.rest, .time(15))]),
                    Block(repeats: 4, steps: [Step(.work, .distance(50), drill: "fist"), Step(.rest, .time(15))]),
                    Block(repeats: 6, steps: [Step(.work, .distance(100), .speed(100.0 / 112, 100.0 / 106)), Step(.rest, .time(20))]),
                    Block(steps: [Step(.coolDown, .distance(200))]),
                ], poolLength: 25, changed: ago(2)),
            Workout(
                title: String(localized: "Threshold intervals"), sport: .ride,
                blocks: [
                    Block(steps: [Step(.warmUp, .time(900), .power(0.5, 0.75))]),
                    Block(repeats: 3, steps: [Step(.work, .time(720), .power(0.92, 0.98)), Step(.recovery, .time(300), .power(0.5, 0.55))]),
                    Block(steps: [Step(.coolDown, .time(600), .power(0.4, 0.6))]),
                ], changed: ago(3)),
            Workout(
                title: String(localized: "Kilometre repeats"), sport: .run,
                blocks: [
                    Block(steps: [Step(.warmUp, .distance(2000))]),
                    Block(
                        repeats: 5,
                        steps: [Step(.work, .distance(1000), .speed(1000.0 / 265, 1000.0 / 255)), Step(.recovery, .time(120))]),
                    Block(steps: [Step(.coolDown, .distance(1500))]),
                ], changed: ago(4)),
            Workout(
                title: String(localized: "Park loop"), sport: .run,
                route: Route(
                    points: DemoLoop.points.map { Route.Point(latitude: $0.latitude, longitude: $0.longitude, altitude: $0.altitude) },
                    notes: [Route.Note(distance: 5200, text: String(localized: "Water and a gel"))], terrain: .run), changed: ago(5)),
        ]
    }
}
