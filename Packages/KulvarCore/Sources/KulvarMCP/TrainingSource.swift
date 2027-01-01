import Foundation
import KulvarModel
import KulvarStats
import KulvarStorage

/// What the tools read from. Nothing in here can change anything.
public struct TrainingSource: Sendable {
    var store: ActivityStore
    var goals: [Goal]
    var races: [Race]
    var isDemo: Bool
    /// Where the training comes from, such as "Garmin".
    var name: String
    var track: @Sendable (Activity) async throws -> Track?

    /// `track` returns nil when an activity has no recording, or none on this Mac yet.
    public init(
        store: ActivityStore, goals: [Goal], races: [Race] = [], isDemo: Bool, name: String,
        track: @escaping @Sendable (Activity) async throws -> Track?
    ) {
        self.store = store
        self.goals = goals
        self.races = races
        self.isDemo = isDemo
        self.name = name
        self.track = track
    }
}

/// Why a request was turned down, in words the assistant can pass on.
public struct Refusal: LocalizedError, Equatable {
    public var errorDescription: String?

    init(_ reason: String) { errorDescription = reason }

    public static let turnedOff = Refusal(
        "AI access is turned off in Kulvar. Ask the user to turn it on in Kulvar's settings, under AI apps.")
    public static let wrongKey = Refusal(
        "Kulvar did not accept the key. Ask the user to copy the setup again from Kulvar's settings, under AI apps.")
    public static let notConnected = Refusal(
        "There is no training data yet. Ask the user to open Kulvar and connect a source of training.")
    public static let outdated = Refusal("Kulvar was updated. Ask the user to open it once, then try again.")
}
