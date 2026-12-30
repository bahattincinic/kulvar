import Foundation
import KulvarConnect
import KulvarModel
import KulvarPolar
import KulvarStorage
import KulvarSync
import Testing

@testable import KulvarDemo

@Suite struct DemoPolarTests {
    private struct Setup {
        let sync: PolarSync
        let store: ActivityStore
        let client: PolarClient

        init() throws {
            store = try ActivityStore()
            client = PolarClient(
                PolarCredentials(clientID: "id", clientSecret: "secret"), keys: PolarKeys(InMemoryKeyStore()),
                transport: DemoPolar(), pacing: .immediate)
            let files = try FileArchive(folder: .temporaryDirectory.appending(path: "KulvarPolar-\(UUID().uuidString)"))
            sync = PolarSync(client: client, store: store, files: files) { $0 }
        }
    }

    /// The same athlete has to look the same, whichever server the training comes from.
    @Test func polarTellsWhatGarminTells() async throws {
        let setup = try Setup()
        try await setup.client.signIn(code: "demo-code")
        try await setup.sync.syncActivities(full: false) { _ in }
        let listed = try await setup.store.activities()
        let garmin = DemoAthlete(now: Calendar.trainingNow()).activities
        #expect(listed.count == garmin.count)
        let runs = (listed.filter { $0.sport == .run }.count, garmin.filter { $0.sport == .run }.count)
        #expect(runs.0 == runs.1)

        let ride = try #require(listed.first { $0.sport == .ride && $0.distance > 40_000 })
        let track = try #require(try await setup.sync.track(for: ride))
        let same = try #require(garmin.first { $0.localStart == ride.localStart })
        #expect(track.samples.contains { $0.latitude != nil && $0.heartRate != nil && $0.power != nil })
        let covered = track.samples.last?.distance ?? 0
        #expect(abs(covered - same.distance) < same.distance * 0.02)
        #expect(track.laps.count > 1)

        let filled = try #require(try await setup.store.activities().first { $0.id == ride.id })
        #expect(filled.trainingLoad == same.trainingLoad)
        #expect(filled.heartRateZoneSeconds.count == 5)
        #expect(try await setup.store.recordEntries().contains { $0.activityID == ride.id })

        // A second look at the list must not wipe what the details added.
        try await setup.sync.syncActivities(full: false) { _ in }
        #expect(try await setup.store.activities().first { $0.id == ride.id } == filled)
        #expect(try await setup.store.fileCounts().downloaded == 1)

        let swim = try #require(listed.first { $0.sport == .swim })
        #expect(try await setup.sync.track(for: swim)?.lengths.isEmpty == false)
    }
}
