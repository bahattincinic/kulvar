import Foundation
import KulvarModel
import KulvarPolar
import KulvarStats
import Observation

/// Everything a person made or chose by hand. It outlives the accounts.
@MainActor @Observable
final class PersonalDataStore {
    let goals: SavedList<Goal>
    let races: SavedList<Race>
    let workouts: WorkoutStore
    let journal: JournalStore
    let body: BodyStore
    let overview: CardLayout<OverviewCard>
    let plan: CardLayout<PlanCard>

    init(_ place: PersonalPlace) {
        goals = SavedList(place)
        races = SavedList(place)
        workouts = WorkoutStore(place)
        journal = JournalStore(place)
        body = BodyStore(place)
        overview = CardLayout(place)
        plan = CardLayout(place)
    }

    /// - Parameter showsBody: Whether the demo starts with recovery and weight turned on.
    func load(demo: Bool, showsBody: Bool) {
        goals.load(demo: demo)
        races.load(demo: demo)
        workouts.load(demo: demo)
        journal.load(demo: demo)
        body.load(demo: demo, isOn: showsBody)
        hideUnusedCards()
        overview.load(demo: demo)
        if demo, body.showsRecovery { overview.add(.recovery) }
        plan.load(demo: demo)
    }

    /// Something that was entered by hand could not be written to this device.
    var failedToSave: Bool {
        goals.failedToSave || races.failedToSave || workouts.failedToSave || journal.failedToSave || body.failedToSave
    }

    /// The overview offers no card for what is turned off.
    func hideUnusedCards() {
        overview.hidden = []
        if !body.showsRecovery { overview.hidden.insert(.recovery) }
        if !body.showsWeight { overview.hidden.insert(.weight) }
    }

    /// Notes and the recordings of races keep to their activities when another source numbers them anew.
    func follow(_ activities: [Activity]) {
        journal.follow(activities)
        var all = races.all
        let moved = all.follow(activities)
        if !moved.isEmpty { races.update(saving: all.filter { moved.contains($0.id) }, removing: []) }
    }

    // MARK: - Races

    /// The race of the plan an activity is the recording of.
    func race(of activity: Activity, among activities: [Activity]) -> Race? {
        races.all.first { $0.isRecorded(by: activity, among: activities) }
    }

    /// What the person said, or else what the source and the plan say.
    func isRace(_ activity: Activity, among activities: [Activity]) -> Bool {
        journal.journal.entry(activity).isRace ?? (activity.isRace == true || race(of: activity, among: activities) != nil)
    }

    func setIsRace(_ isRace: Bool, for activity: Activity, among activities: [Activity]) {
        if !isRace { link(activity, to: nil, among: activities) }
        journal.change(activity) { $0.isRace = isRace }
    }

    /// Makes an activity the recording of a race, or of none.
    func link(_ activity: Activity, to race: Race?, among activities: [Activity]) {
        if var former = self.race(of: activity, among: activities), former.id != race?.id {
            former.recording = .none
            former.recordingStart = nil
            races.save(former)
            journal.change(activity) { $0.isRace = true }
        }
        guard var race else { return }
        race.recording = .activity(activity.id)
        race.recordingStart = activity.start
        races.save(race)
        journal.change(activity) { $0.isRace = true }
    }
}
