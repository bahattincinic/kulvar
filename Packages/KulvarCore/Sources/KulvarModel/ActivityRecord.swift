import Foundation

/// An activity with everything its source said about it, in Kulvar's own terms. Each source makes these from what it
/// gets, so that nothing past it has to know the names any of them uses.
public struct ActivityRecord: Equatable, Codable, Sendable {
    public var activity: Activity
    /// What the source sent, untouched. New features read old activities from it without another download.
    public var raw: Data?
    public var bests: [Best]
    public var readings: Readings
    /// Changes when the activity is edited where it comes from. Nil when the source does not say.
    public var revision: String?

    public init(_ activity: Activity, raw: Data? = nil, bests: [Best] = [], readings: Readings = Readings(), revision: String? = nil) {
        self.activity = activity
        self.raw = raw
        self.bests = bests
        self.readings = readings
        self.revision = revision
    }
}

/// The best of one activity over a distance or a time.
public struct Best: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// The fewest seconds for an amount of metres.
        case time
        /// The most watts held for an amount of seconds.
        case power
    }

    public var kind: Kind
    public var amount: Int
    public var value: Double

    public init(_ kind: Kind, _ amount: Int, _ value: Double) {
        self.kind = kind
        self.amount = amount
        self.value = value
    }
}
