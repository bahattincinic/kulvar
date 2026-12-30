import Foundation

/// Walks through a workout beside the person doing it: what to do now, how long to rest, and what comes next.
/// It keeps no record of the session. That comes from the watch.
public struct Player: Equatable, Sendable {
    public enum Item: Equatable, Sendable {
        /// One set of an exercise, counted from 1.
        case set(Workout.PlannedExercise, number: Int)
        /// One step of a swim or another workout made of steps, with the round it belongs to.
        case step(Workout.Step, round: Int, rounds: Int)
        /// Seconds, or nil to go on when ready.
        case rest(Double?)
    }

    public let items: [Item]
    public private(set) var index = 0
    /// When the running time is up. Nil while nothing is timed or it is paused.
    public private(set) var end: Date?
    /// What is left on a paused clock.
    public private(set) var remaining: Double?

    public init(_ workout: Workout, now: Date = .now) {
        var items: [Item] = []
        for exercise in workout.exercises {
            for number in 1...max(1, exercise.sets) {
                items.append(.set(exercise, number: number))
                items.append(.rest(exercise.rest))
            }
        }
        for block in workout.blocks {
            for round in 1...block.repeats {
                for step in block.steps {
                    if step.kind == .rest {
                        if case .time(let seconds) = step.length { items.append(.rest(seconds)) } else { items.append(.rest(nil)) }
                    } else {
                        items.append(.step(step, round: round, rounds: block.repeats))
                    }
                }
            }
        }
        // Nothing to rest for at the end, and no rest of no length.
        items.removeAll { $0 == .rest(0) }
        while case .rest? = items.last { items.removeLast() }
        self.items = items
        startClock(now: now)
    }

    public var current: Item? { items.indices.contains(index) ? items[index] : nil }
    public var isOver: Bool { index >= items.count }
    public var isPaused: Bool { remaining != nil }

    /// The next thing to do, past any rest.
    public var next: Item? {
        items.dropFirst(index + 1).first { if case .rest = $0 { false } else { true } }
    }

    /// Sets and steps done, of all there are.
    public var progress: (done: Int, total: Int) {
        func count(_ items: some Sequence<Item>) -> Int { items.count { if case .rest = $0 { false } else { true } } }
        return (count(items.prefix(index)), count(items))
    }

    /// How long the current item lasts, when the clock decides.
    public var duration: Double? {
        switch current {
        case .rest(let seconds): seconds
        case .set(let exercise, _): if case .seconds(let seconds) = exercise.amount { seconds } else { nil }
        case .step(let step, _, _): if case .time(let seconds) = step.length { seconds } else { nil }
        case nil: nil
        }
    }

    public func timeLeft(at now: Date) -> Double? { remaining ?? end.map { max(0, $0.timeIntervalSince(now)) } }

    public mutating func advance(now: Date) {
        guard !isOver else { return }
        index += 1
        startClock(now: now)
    }

    /// Back to the exercise or step before, not to the rest in between.
    public mutating func goBack(now: Date) {
        guard index > 0 else { return }
        index -= 1
        while index > 0, case .rest? = current { index -= 1 }
        startClock(now: now)
    }

    /// Goes on by itself once the time is up. True when it did.
    public mutating func tick(now: Date) -> Bool {
        guard let end, now >= end else { return false }
        advance(now: now)
        return true
    }

    public mutating func addTime(_ seconds: Double) {
        if let remaining { self.remaining = max(1, remaining + seconds) } else { end = end?.addingTimeInterval(seconds) }
    }

    public mutating func togglePause(now: Date) {
        if let remaining {
            end = now.addingTimeInterval(remaining)
            self.remaining = nil
        } else if let left = timeLeft(at: now) {
            remaining = left
            end = nil
        }
    }

    private mutating func startClock(now: Date) {
        remaining = nil
        end = duration.map(now.addingTimeInterval)
    }
}
