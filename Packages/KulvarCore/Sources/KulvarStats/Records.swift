import Foundation
import KulvarModel

/// Personal records: the best ever, and the best of each year.
public struct Records: Sendable {
    public struct Best: Equatable, Sendable {
        public var value: Double
        public var activity: Activity
    }

    public struct Record: Identifiable, Sendable {
        public var kind: RecordKind
        public var best: Best
        public var byYear: [Int: Best]
        public var id: RecordKind { kind }
    }

    public private(set) var records: [Record] = []

    /// `entries` holds what Garmin worked out. Distance, time and climb are read from the activities.
    public init(_ activities: [Activity], entries: [RecordEntry]) {
        let byID = Dictionary(uniqueKeysWithValues: activities.map { ($0.id, $0) })
        let measured = Dictionary(grouping: entries, by: \.kind)
        for kind in RecordKind.all {
            let candidates: [Best]
            if kind.garminField != nil {
                candidates = (measured[kind] ?? []).compactMap { entry in
                    byID[entry.activityID].map { Best(value: entry.value, activity: $0) }
                }
            } else {
                candidates = activities.filter { $0.sport == kind.sport }.map { activity in
                    let value: Double =
                        switch kind.measure {
                        case .distance: activity.distance
                        case .climb: activity.elevationGain
                        default: activity.duration
                        }
                    return Best(value: value, activity: activity)
                }
            }
            let valid = candidates.filter { $0.value > 0 && kind.isPlausible($0.value) }
            // On a tie the first to do it keeps the record.
            func best(_ group: [Best]) -> Best? {
                group.min { left, right in
                    guard left.value != right.value else { return left.activity.localStart < right.activity.localStart }
                    return kind.isLowerBetter ? left.value < right.value : left.value > right.value
                }
            }
            guard let record = best(valid) else { continue }
            let years = Dictionary(grouping: valid) {
                Calendar.training.component(.year, from: $0.activity.localStart)
            }
            records.append(Record(kind: kind, best: record, byYear: years.compactMapValues(best)))
        }
    }
}

extension Records.Record {
    /// The best of one year against that of another.
    public struct Change: Equatable, Sendable {
        public var isBetter: Bool
        /// How far apart the two are, never negative. Zero when they are the same.
        public var difference: Double
    }

    /// Nil unless there is something from both years.
    public func change(in year: Int, since other: Int) -> Change? {
        guard let new = byYear[year]?.value, let old = byYear[other]?.value else { return nil }
        return Change(isBetter: kind.isLowerBetter ? new < old : new > old, difference: abs(new - old))
    }
}
