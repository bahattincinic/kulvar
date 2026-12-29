import Foundation
import KulvarModel

/// What a group of activities adds up to.
public struct Totals: Equatable, Sendable {
    public var count = 0
    public var duration = 0.0
    public var distance = 0.0
    public var elevation = 0.0

    public init() {}

    public init(_ activities: some Sequence<Activity>) {
        for activity in activities { add(activity) }
    }

    public mutating func add(_ activity: Activity) {
        count += 1
        duration += activity.duration
        distance += activity.distance
        elevation += activity.elevationGain
    }

    public mutating func merge(_ other: Totals) {
        count += other.count
        duration += other.duration
        distance += other.distance
        elevation += other.elevation
    }

    public subscript(metric: Metric) -> Double {
        switch metric {
        case .distance: distance
        case .duration: duration
        case .elevation: elevation
        case .count: Double(count)
        }
    }
}

public enum Metric: String, CaseIterable, Identifiable, Codable, Sendable {
    case distance, duration, elevation, count
    public var id: String { rawValue }
}
