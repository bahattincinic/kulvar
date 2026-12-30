import Foundation
import KulvarDemo
import KulvarGarmin
import KulvarModel
import KulvarStats
import KulvarStorage
import KulvarSync
import Testing

@Suite struct DemoTests {
    /// From key to drawn profile, through every layer below the interface.
    @Test func demoDataPassesThroughTheWholePipeline() async throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let store = try ActivityStore()
        let folder = FileManager.default.temporaryDirectory.appending(path: "kulvar-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let engine = SyncEngine(
            client: GarminClient(apiKey: "demo", transport: DemoGarmin(now: now), pacing: .immediate),
            store: store, files: try FileArchive(folder: folder))

        #expect(try await engine.syncActivities(now: now).added > 600)
        let activities = try await store.activities()
        #expect(Set(activities.map(\.sport)) == [.run, .ride, .swim, .strength, .yoga])

        for typeKey in ["running", "cycling"] {
            let activity = try #require(activities.first { $0.typeKey == typeKey })
            let profile = TrackProfile(try #require(try await engine.track(for: activity.id)))
            #expect(profile.hasRoute && profile.hasAltitude)
            #expect(abs(profile.distance / activity.distance - 1) < 0.01)
        }
        let swim = try #require(activities.first { $0.sport == .swim })
        let track = try #require(try await engine.track(for: swim.id))
        #expect(Double(track.lengths.count) * 25 == swim.distance)
    }

    @Test func refusesTheWrongKey() async {
        let client = GarminClient(
            apiKey: DemoGarmin.refusedKey, transport: DemoGarmin(), pacing: .immediate)
        await #expect(throws: GarminError.invalidKey) { try await client.checkKey() }
    }
}
