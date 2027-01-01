import Foundation
import KulvarHealth
import KulvarModel
import KulvarStorage

/// Single measures from Apple Health beside a training source, for those who sleep or walk with another device.
public struct HealthDays: Sendable {
    private let reader: any HealthReader
    private let store: ActivityStore

    public init(reader: any HealthReader, store: ActivityStore) {
        self.reader = reader
        self.store = store
    }

    /// Reads these measures, and deletes what was read of any other.
    public func sync(_ measures: Set<RecoveryMeasure>, now: Date) async throws {
        guard !measures.isEmpty else { return try await store.deleteDays(of: .appleHealth) }
        try await reader.requestDays(measures)
        // All of them go back as far as the one that lacks most, because whole days are replaced.
        var ranges: [ClosedRange<Date>] = []
        for measure in measures {
            ranges.append(DaySpan.range(since: try await store.date(for: .health(measure)), reach: 363, now: now))
        }
        let range = ranges.max { $0.lowerBound > $1.lowerBound }!
        let days = try await reader.days(in: range, measures)
        try await store.replaceDays(from: range.lowerBound, of: .appleHealth, with: days)
        for measure in RecoveryMeasure.allCases {
            if !measures.contains(measure) {
                // Its days are gone from now on, so all of them are wanted if it is ever chosen again.
                try await store.forget(.health(measure))
            } else if days.contains(where: { measure.value($0) != nil }) {
                // Health looks empty until permission is given, and then all of it is wanted.
                try await store.set(now, for: .health(measure))
            }
        }
    }
}
