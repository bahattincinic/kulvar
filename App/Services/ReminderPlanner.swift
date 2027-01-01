import Foundation
import KulvarModel
import KulvarStats
import Observation

/// Keeps the planned reminders in step with the races.
@MainActor @Observable
final class ReminderPlanner {
    private let reminders: RaceReminders?
    private let sessions: SessionStore
    private let races: SavedList<Race>

    init(_ reminders: RaceReminders?, sessions: SessionStore, races: SavedList<Race>) {
        self.reminders = reminders
        self.sessions = sessions
        self.races = races
    }

    /// The demo's races are invented, so nobody is woken for them.
    func update() {
        if !sessions.isDemo { reminders?.schedule(races.all.reminders(now: Calendar.trainingNow())) }
    }

    /// Asks for permission if nobody has yet. What was planned before the answer is lost, so it is planned again.
    func allow() async -> Bool {
        guard let reminders else { return false }
        let isAllowed = await reminders.requestPermission()
        if isAllowed { update() }
        return isAllowed
    }
}
