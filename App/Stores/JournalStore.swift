import Foundation
import KulvarModel
import KulvarStats
import Observation

/// Keeps the notes and the gear in a file of their own. The demo has its own and forgets changes.
@MainActor @Observable
final class JournalStore {
    private(set) var journal = Journal()
    /// Set when the file could not be written, until the next time it can.
    private(set) var failedToSave = false
    private var isDemo = false
    /// The file could not be read, so what is missing was not deleted.
    @ObservationIgnored var wasBroken = false
    @ObservationIgnored var onChange: () -> Void = {}
    private static let file = SavedFile(name: "Journal.json")

    func load(demo: Bool) {
        isDemo = demo
        journal = demo ? .demo : Self.file.read(Journal.self, isBroken: &wasBroken) ?? Journal()
    }

    func change(_ edit: (inout Journal) -> Void) {
        edit(&journal)
        store()
    }

    func change(_ activity: Activity, _ edit: (inout Journal.Entry) -> Void) {
        var entry = journal.entry(activity)
        edit(&entry)
        change { $0.save(entry) }
    }

    /// To be called with every new list of activities.
    func follow(_ activities: [Activity]) {
        var moved = journal
        guard moved.follow(activities) else { return }
        journal = moved
        store()
    }

    private func store() {
        defer { onChange() }
        if !isDemo { failedToSave = !Self.file.write(journal) }
    }
}

extension Journal {
    fileprivate static var demo: Journal {
        var journal = Journal()
        // The long run of the last Sunday, which the demo never skips.
        let sunday = Period(.week, containing: Calendar.trainingNow()).start.addingTimeInterval(-86_400)
        let start = sunday.addingTimeInterval(8.5 * 3600)
        var entry = Entry(
            Activity(
                id: Int64(sunday.timeIntervalSince1970 / 86_400) * 10, name: "", typeKey: "running", start: start,
                localStart: start, duration: 0))
        entry.note = String(localized: "Windy on the way back. Legs were fine until 15 km, a gel at 9 km helped.")
        journal.save(entry)

        func ago(_ days: Double) -> Date { Calendar.trainingNow().addingTimeInterval(-days * 86_400) }
        let old = Gear(kind: .shoes, brand: "Fleet", model: "Daily 2", limit: 800_000, isRetired: true)
        let daily = Gear(kind: .shoes, brand: "Fleet", model: "Daily 3", limit: 700_000)
        let racing = Gear(kind: .shoes, name: String(localized: "Race day"), brand: "Fleet", model: "Carbon", startDistance: 42_000, limit: 400_000)
        let bike = Gear(kind: .bike, name: "Rüzgâr", brand: "Vento", model: "Climb SL")
        for gear in [old, daily, racing, bike] { journal.save(gear) }
        journal.setDefault(old.id, for: .run, from: ago(260))
        journal.setDefault(daily.id, for: .run, from: ago(100))
        journal.setDefault(bike.id, for: .ride, from: ago(500))
        return journal
    }
}
