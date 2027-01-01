import Foundation
import KulvarModel
import KulvarStorage
import Testing

private func activity(_ id: Int64, day: Int, name: String = "Run") -> Activity {
    let date = Date(timeIntervalSince1970: Double(day) * 86_400)
    return Activity(
        id: id, name: name, typeKey: "running", start: date, localStart: date, duration: 60, distance: 200,
        heartRateZoneSeconds: [1, 2, 3, 4, 5])
}

@Suite struct ActivityStoreTests {
    @Test func returnsWhatWasSavedNewestFirst() async throws {
        let store = try ActivityStore()
        let (old, new) = (activity(1, day: 10), activity(2, day: 20))
        try await store.save([ActivityRecord(old), ActivityRecord(new)])
        #expect(try await store.activities() == [new, old])
    }

    @Test func updatingKeepsTheFileState() async throws {
        let store = try ActivityStore()
        try await store.save([ActivityRecord(activity(1, day: 1))])
        try await store.setFileState(.downloaded, for: 1)
        try await store.save([ActivityRecord(activity(1, day: 1, name: "Renamed"))])
        #expect(try await store.activities().map(\.name) == ["Renamed"])
        #expect(try await store.pendingFiles().isEmpty)
    }

    @Test func deletingRemovesTheSourceToo() async throws {
        let store = try ActivityStore()
        try await store.save([ActivityRecord(activity(1, day: 1)), ActivityRecord(activity(2, day: 2))])
        try await store.delete(ids: [1])
        #expect(try await store.pendingFiles() == [2])
    }

    @Test func survivesReopening() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "kulvar.sqlite")
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        do {
            let store = try ActivityStore(at: url, source: "garmin")
            try await store.save([ActivityRecord(activity(1, day: 1))])
            try await store.set(date, for: .lastSync)
        }
        let store = try ActivityStore(at: url, source: "garmin")
        #expect(try await store.activities().count == 1)
        #expect(try await store.date(for: .lastSync) == date)
        try await store.erase()
        #expect(try await store.activities().isEmpty)
    }

    @Test func activitiesOfAnotherSourceAreNotTakenOver() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "kulvar.sqlite")
        try await ActivityStore(at: url, source: "garmin").save([ActivityRecord(activity(1, day: 1))])
        #expect(throws: ActivityStore.OtherSource.self) { try ActivityStore(at: url, source: "polar") }
        #expect(try await ActivityStore(at: url, source: "garmin").activities().count == 1)
    }

    @Test func publishesChanges() async throws {
        let store = try ActivityStore()
        var updates = store.activityUpdates().makeAsyncIterator()
        #expect(try await updates.next()?.isEmpty == true)
        try await store.save([ActivityRecord(activity(1, day: 1))])
        #expect(try await updates.next()?.count == 1)
    }
}
