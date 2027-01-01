import Foundation
import KulvarModel
import KulvarStats
import KulvarStorage
import Testing

@testable import Kulvar

/// What a person entered by hand is nowhere else, so no error may cost it.
@MainActor @Suite struct PersonalDataTests {
    private let device = TestDevice()
    private let goal = Goal(granularity: .week, metric: .duration, target: 3600)

    private func store() -> PersonalDataStore {
        let store = PersonalDataStore(device.place)
        store.load(demo: false, showsBody: false)
        return store
    }

    private func items(_ store: PersonalDataStore) -> PersonalData {
        let app = device.makeApp()
        return PersonalData(personal: store, body: app.body, activities: [])
    }

    @Test func oneGoalThatCannotBeReadDoesNotTakeTheOthersWithIt() throws {
        defer { device.cleanUp() }
        let good = try JSONSerialization.jsonObject(with: JSONEncoder().encode(goal))
        let strange: [String: Any] = ["id": UUID().uuidString, "metric": "smiles"]
        device.place.settings.set(try JSONSerialization.data(withJSONObject: [strange, good]), forKey: "goals")
        let first = store()
        #expect(first.goals.all == [goal])
        // Nor does the next change take it away.
        first.goals.save(Goal(granularity: .year, metric: .distance, target: 1))
        let kept = try JSONSerialization.jsonObject(with: try #require(device.place.settings.data(forKey: "goals"))) as? [[String: Any]]
        #expect(kept?.count == 3 && kept?.contains { $0["metric"] as? String == "smiles" } == true)
        #expect(!items(first).mayBeDeleted("goal/\(strange["id"]!)"))
        #expect(items(first).mayBeDeleted("goal/\(UUID().uuidString)"))
    }

    @Test func aDamagedFileIsKeptAside() throws {
        defer { device.cleanUp() }
        try FileManager.default.createDirectory(at: device.folder, withIntermediateDirectories: true)
        try Data("half a fi".utf8).write(to: device.folder.appending(path: "Journal.json"))
        let store = store()
        #expect(!items(store).mayBeDeleted("gear/1"))
        store.journal.change { $0.save(Gear(kind: .shoes, brand: "A", model: "B")) }
        #expect(!store.failedToSave && self.store().journal.journal.gear.count == 1)
        let names = try FileManager.default.contentsOfDirectory(atPath: device.folder.path)
        let aside = try #require(names.first { $0.hasPrefix("Journal.json.unreadable") })
        #expect(try Data(contentsOf: device.folder.appending(path: aside)) == Data("half a fi".utf8))
    }

    /// As on a locked iPhone: the file is fine and cannot be opened now.
    @Test(arguments: [true, false]) func aFileThatCannotBeOpenedIsNotOverwritten(isFolderLocked: Bool) throws {
        defer { device.cleanUp() }
        let first = store()
        first.body.save([BodyWeight(day: Date(timeIntervalSince1970: 0), kilograms: 70)])
        let file = device.folder.appending(path: "Weight.json")
        let before = try Data(contentsOf: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        if isFolderLocked { try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: device.folder.path) }
        let second = store()
        #expect(second.body.ownWeights.isEmpty)
        second.body.save([BodyWeight(day: Date(timeIntervalSince1970: 86_400), kilograms: 71)])
        #expect(second.failedToSave == isFolderLocked)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: device.folder.path)
        // Either it is still there, or it was put aside.
        let names = try FileManager.default.contentsOfDirectory(atPath: device.folder.path)
        let kept = device.folder.appending(path: try #require(names.first { $0.hasPrefix("Weight.json") && ($0 == "Weight.json") == isFolderLocked }))
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: kept.path)
        #expect(try Data(contentsOf: kept) == before)
    }

    /// The settings were lost and the record of what was shared was not. That is no deletion on every device.
    @Test func whatWasLostHereIsNotDeletedElsewhere() throws {
        defer { device.cleanUp() }
        let first = store()
        first.goals.save(goal)
        var ledger = Ledger()
        ledger.record(items(first).items(), now: .now, known: PersonalData.normalized)
        device.place.settings.removeObject(forKey: "goals")
        let second = store()
        let data = items(second)
        ledger.record(data.items(), now: .now, known: PersonalData.normalized, mayBeDeleted: data.mayBeDeleted)
        data.apply(ledger.values, deletesOthers: true)
        #expect(second.goals.all == [goal])
        // Deleting the last one by hand still is one.
        second.goals.remove(goal)
        ledger.record(data.items(), now: .now, known: PersonalData.normalized, mayBeDeleted: data.mayBeDeleted)
        #expect(ledger.values.isEmpty)
    }

    /// Two devices with different sources would otherwise renumber a race's recording in turns.
    @Test func aRaceHasTheNumberItHasElsewhere() {
        defer { device.cleanUp() }
        let start = Date(timeIntervalSince1970: 1_000_000)
        var race = Race(title: "Ten", on: start, kind: .tenK, recording: .activity(2), recordingStart: start)
        let here = store()
        here.races.save(race)
        race.recording = .activity(1)
        var ledger = Ledger()
        ledger.record([PersonalData.Kind.race.key(race.id): String(decoding: try! JSONEncoder().encode(race), as: UTF8.self)], now: .now, known: PersonalData.normalized)
        let data = items(here)
        let before = ledger
        ledger.record(data.items(known: ledger.values), now: .now, known: PersonalData.normalized)
        #expect(ledger == before)
        data.apply(ledger.values, deletesOthers: true)
        #expect(here.races.all.first?.recording == .activity(2))

        // Edited there, it comes with their number and still means the activity that is here.
        race.title = "Ten in the rain"
        ledger.record([PersonalData.Kind.race.key(race.id): String(decoding: try! JSONEncoder().encode(race), as: UTF8.self)], now: .now, known: PersonalData.normalized)
        let run = Activity(id: 2, name: "", typeKey: "running", start: start, localStart: start, duration: 60)
        PersonalData(personal: here, body: data.body, activities: [run]).apply(ledger.values, deletesOthers: true)
        #expect(here.races.all.first?.title == "Ten in the rain")
        #expect(here.races.all.first?.recording == .activity(2))
    }
}
