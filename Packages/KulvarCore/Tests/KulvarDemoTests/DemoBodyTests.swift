import Foundation
import KulvarConnect
import KulvarGarmin
import KulvarHealth
import KulvarModel
import KulvarPolar
import KulvarStorage
import KulvarSync
import Testing

@testable import KulvarDemo

/// The same nights and weights have to arrive, whichever source they pass through.
@Suite struct DemoBodyTests {
    private let body = DemoBody(DemoAthlete(now: Calendar.trainingNow()))

    private func files() throws -> FileArchive {
        try FileArchive(folder: .temporaryDirectory.appending(path: "KulvarBody-\(UUID().uuidString)"))
    }

    @Test func garminTellsDaysAndWeights() async throws {
        let store = try ActivityStore()
        let client = GarminClient(apiKey: "demo", transport: DemoGarmin(), pacing: .immediate)
        let sync = SyncEngine(client: client, store: store, files: try files())
        try await sync.syncDays(now: .now)
        try await sync.syncWeights(now: .now)
        #expect(try await store.days() == body.days)
        #expect(try await store.weights(from: .source).map(\.day) == body.weights.map(\.day))
        // Once more reads only the last days, and changes nothing.
        try await sync.syncDays(now: .now)
        #expect(try await store.days() == body.days)
    }

    @Test func polarTellsDaysAndWeights() async throws {
        let store = try ActivityStore()
        let client = PolarClient(
            PolarCredentials(clientID: "id", clientSecret: "secret"), keys: PolarKeys(InMemoryKeyStore()), transport: DemoPolar(),
            pacing: .immediate)
        try await client.signIn(code: DemoPolar.code)
        let sync = PolarSync(client: client, store: store, files: try files()) { $0 }
        // Connected before anyone asked for more than the training.
        await #expect(throws: PolarError.refused) { try await sync.syncDays(now: .now) }
        try await client.signIn(code: DemoPolar.codeWithExtras)
        try await sync.syncDays(now: .now)
        try await sync.syncWeights(now: .now)
        var expected = Array(body.days.suffix(90))
        for index in expected.indices { expected[index].restingHeartRate = nil }
        #expect(try await store.days() == expected)
        #expect(try await store.weights(from: .source) == body.weights)
    }

    @Test func appleHealthTellsDays() async throws {
        let store = try ActivityStore()
        try await HealthSync(reader: DemoHealth(), store: store) { _ in "" }.syncDays(now: .now)
        #expect(try await store.days() == body.days)
    }
}
