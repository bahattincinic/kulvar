/// Something a personal record can be held in.
public struct RecordKind: Hashable, Sendable {
    public enum Measure: Hashable, Sendable {
        /// Fastest time over a distance in metres.
        case time(over: Int)
        /// Best average power over a number of seconds.
        case power(for: Int)
        case distance, duration, climb
    }

    public var sport: Sport
    public var measure: Measure

    public init(_ sport: Sport, _ measure: Measure) {
        self.sport = sport
        self.measure = measure
    }

    /// Everything records are kept in, in the order it is shown.
    public static let all: [RecordKind] =
        [1000, 5000, 10_000, 21_098, 42_195].map { RecordKind(.run, .time(over: $0)) }
        + [RecordKind(.run, .distance), RecordKind(.run, .climb)]
        + [5, 60, 300, 1200, 3600].map { RecordKind(.ride, .power(for: $0)) }
        + [RecordKind(.ride, .distance), RecordKind(.ride, .duration), RecordKind(.ride, .climb)]
        + [100, 400, 1000, 1500].map { RecordKind(.swim, .time(over: $0)) }
        + [RecordKind(.swim, .distance)]

    public var isLowerBetter: Bool { if case .time = measure { true } else { false } }

    /// What the value is looked up by, when it is a part of an activity and not all of it.
    public var best: (kind: Best.Kind, amount: Int)? {
        switch measure {
        case .time(let metres): (.time, metres)
        case .power(let seconds): (.power, seconds)
        default: nil
        }
    }

    /// Faster than anyone has ever been means the GPS jumped.
    public var isPlausible: (Double) -> Bool {
        let limits: [RecordKind: Double] = [
            .init(.run, .time(over: 1000)): 131, .init(.run, .time(over: 5000)): 755,
            .init(.run, .time(over: 10_000)): 1571, .init(.run, .time(over: 21_098)): 3400,
            .init(.run, .time(over: 42_195)): 7200, .init(.swim, .time(over: 100)): 44,
            .init(.swim, .time(over: 400)): 212, .init(.swim, .time(over: 1000)): 540,
            .init(.swim, .time(over: 1500)): 850,
        ]
        let limit = limits[self] ?? 0
        return { $0 > limit }
    }
}

/// One activity's best in one kind of record.
public struct RecordEntry: Equatable, Sendable {
    public var kind: RecordKind
    public var activityID: Int64
    public var value: Double

    public init(kind: RecordKind, activityID: Int64, value: Double) {
        self.kind = kind
        self.activityID = activityID
        self.value = value
    }
}
