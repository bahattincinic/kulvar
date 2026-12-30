import Foundation
import KulvarModel

/// A session someone means to do. It is no activity: what was really done still comes from the watch.
public struct Workout: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var sport: Sport
    public var note: String
    public var blocks: [Block]
    /// In metres, for swims in a pool.
    public var poolLength: Double?
    /// For strength sessions, which have no blocks.
    public var exercises: [PlannedExercise]
    /// For routes to follow, drawn or taken from a file.
    public var route: Route?
    public var changed: Date

    public init(
        id: UUID = UUID(), title: String, sport: Sport, note: String = "", blocks: [Block] = [],
        poolLength: Double? = nil, exercises: [PlannedExercise] = [], route: Route? = nil, changed: Date = .now
    ) {
        self.id = id
        self.title = title
        self.sport = sport
        self.note = note
        self.blocks = blocks
        self.poolLength = poolLength
        self.exercises = exercises
        self.route = route
        self.changed = changed
    }

    /// One exercise of a strength session.
    public struct PlannedExercise: Identifiable, Codable, Equatable, Hashable, Sendable {
        public var id: UUID
        /// Its ID in `ExerciseLibrary`.
        public var exercise: String
        public var sets: Int
        public var amount: Amount
        /// In kilograms. Nil without weights.
        public var weight: Double?
        /// Seconds between sets.
        public var rest: Double

        public init(
            id: UUID = UUID(), exercise: String, sets: Int = 3, amount: Amount = .repetitions(10), weight: Double? = nil,
            rest: Double = 90
        ) {
            self.id = id
            self.exercise = exercise
            self.sets = sets
            self.amount = amount
            self.weight = weight
            self.rest = rest
        }
    }

    public enum Amount: Codable, Equatable, Hashable, Sendable { case repetitions(Int), seconds(Double) }

    /// Steps done one after the other, as often as `repeats` says.
    public struct Block: Identifiable, Codable, Equatable, Hashable, Sendable {
        public var id: UUID
        public var repeats: Int
        public var steps: [Step]

        public init(id: UUID = UUID(), repeats: Int = 1, steps: [Step]) {
            self.id = id
            self.repeats = max(1, repeats)
            self.steps = steps
        }
    }

    public struct Step: Identifiable, Codable, Equatable, Hashable, Sendable {
        public var id: UUID
        public var kind: Kind
        public var length: Length
        public var target: Target
        public var note: String
        /// The drill to swim, by its ID in `DrillLibrary`.
        public var drill: String?

        public init(
            id: UUID = UUID(), _ kind: Kind, _ length: Length, _ target: Target = .none, note: String = "",
            drill: String? = nil
        ) {
            self.id = id
            self.kind = kind
            self.length = length
            self.target = target
            self.note = note
            self.drill = drill
        }
    }

    public enum Kind: String, CaseIterable, Codable, Sendable { case warmUp, work, recovery, rest, coolDown }

    public enum Length: Codable, Equatable, Hashable, Sendable {
        /// Seconds.
        case time(Double)
        /// Metres.
        case distance(Double)
        /// Until the lap button is pressed.
        case open
    }

    /// The low end comes first. A warm-up climbs from low to high and a cool-down falls from high to low.
    public enum Target: Codable, Equatable, Hashable, Sendable {
        case none
        /// Shares of threshold power, so 0.9 is 90% of FTP.
        case power(Double, Double)
        /// Beats per minute.
        case heartRate(Double, Double)
        /// Metres per second, slower end first.
        case speed(Double, Double)
    }

    /// Every step in the order it is done, with the repeats written out.
    public var allSteps: [Step] { blocks.flatMap { block in (0..<block.repeats).flatMap { _ in block.steps } } }

    /// A copy that can be changed without touching the original.
    public func duplicate(title: String) -> Workout {
        var copy = self
        copy.id = UUID()
        copy.title = title
        copy.changed = .now
        return copy
    }
}

/// What turns shares into watts and distances into minutes.
public struct Athlete: Codable, Equatable, Sendable {
    /// Threshold power in watts.
    public var ftp: Double?
    /// Metres per second that can be held for about an hour, per sport.
    public var runThreshold: Double
    public var swimThreshold: Double

    public init(ftp: Double? = nil, runThreshold: Double = 1000 / 300, swimThreshold: Double = 100 / 120) {
        self.ftp = ftp
        self.runThreshold = runThreshold
        self.swimThreshold = swimThreshold
    }

    /// A speed for steps that name none, to estimate how long they take.
    func easySpeed(_ sport: Sport) -> Double {
        switch sport {
        case .run: runThreshold * 0.8
        case .swim: swimThreshold * 0.9
        case .walk: 1.4
        default: 7.5
        }
    }
}

extension Workout {
    /// Seconds and metres a step takes. Whichever is not given is estimated from its target. Nil for open steps.
    public func extent(of step: Step, athlete: Athlete) -> (duration: Double, distance: Double)? {
        let speed: Double =
            switch step.target {
            case .speed(let low, let high): (low + high) / 2
            default: step.kind == .rest ? 0 : athlete.easySpeed(sport)
            }
        switch step.length {
        case .time(let seconds): return (seconds, seconds * speed)
        case .distance(let metres): return (speed > 0 ? metres / speed : 0, metres)
        case .open: return nil
        }
    }

    public func duration(for athlete: Athlete) -> Double {
        allSteps.reduce(0) { $0 + (extent(of: $1, athlete: athlete)?.duration ?? 0) }
    }

    public func distance(for athlete: Athlete) -> Double {
        allSteps.reduce(0) { $0 + (extent(of: $1, athlete: athlete)?.distance ?? 0) }
    }

    /// How hard a step is as a share of threshold, for the height of its bar.
    public func intensity(of step: Step, athlete: Athlete) -> ClosedRange<Double> {
        func range(_ low: Double, _ high: Double) -> ClosedRange<Double> { min(low, high)...max(low, high) }
        switch step.target {
        case .power(let low, let high): return range(low, high)
        case .speed(let low, let high):
            let threshold = sport == .swim ? athlete.swimThreshold : sport == .run ? athlete.runThreshold : 10
            return range(low / threshold, high / threshold)
        // Threshold sits near 170 beats for most people, close enough for a drawing.
        case .heartRate(let low, let high): return range(low / 170, high / 170)
        case .none:
            switch step.kind {
            case .warmUp, .coolDown: return 0.55...0.55
            case .work: return 0.85...0.85
            case .recovery: return 0.5...0.5
            case .rest: return 0.15...0.15
            }
        }
    }
}
