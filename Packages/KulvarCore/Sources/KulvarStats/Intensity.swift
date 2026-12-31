import Foundation
import KulvarModel

/// How the time of endurance training was spread over easy, moderate and hard, by heart rate.
///
/// Strength and the like are left out: a pulse between two sets says little about how hard they were.
public struct Intensity: Codable, Equatable, Sendable {
    /// Seconds in zones 1 and 2, in zone 3, and in zones 4 and 5.
    public private(set) var easy = 0.0
    public private(set) var moderate = 0.0
    public private(set) var hard = 0.0
    /// How many sessions there were, and how many of them have zones.
    public private(set) var sessions = 0
    public private(set) var measured = 0

    public static let sports: Set<Sport> = [.run, .ride, .swim, .multisport]

    /// - Parameter activities: Of any sport and time. Only those in `interval` count.
    public init(_ activities: [Activity], in interval: DateInterval) {
        for activity in activities
        where Self.sports.contains(activity.sport) && activity.localStart >= interval.start && activity.localStart < interval.end {
            sessions += 1
            let zones = activity.heartRateZoneSeconds
            guard zones.reduce(0, +) > 0 else { continue }
            measured += 1
            for (index, seconds) in zones.enumerated() {
                switch index {
                case ...1: easy += seconds
                case 2: moderate += seconds
                default: hard += seconds
                }
            }
        }
    }

    public init(easy: Double, moderate: Double, hard: Double, sessions: Int, measured: Int) {
        (self.easy, self.moderate, self.hard) = (easy, moderate, hard)
        (self.sessions, self.measured) = (sessions, measured)
    }

    public var total: Double { easy + moderate + hard }
    /// From 0 to 1. Nil when nothing was measured.
    public var easyShare: Double? { total > 0 ? easy / total : nil }

    /// The four weeks up to and with today.
    public static func fourWeeks(until now: Date) -> DateInterval {
        let tomorrow = Calendar.training.startOfDay(for: now).addingTimeInterval(86_400)
        return DateInterval(start: tomorrow.addingTimeInterval(-28 * 86_400), end: tomorrow)
    }
}
