import Foundation
import KulvarConnect
import KulvarGarmin
import KulvarHealth
import KulvarModel
import KulvarPolar
import KulvarRecording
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

    @Test func singleMeasuresComeFromAppleHealth() async throws {
        let store = try ActivityStore()
        let health = HealthDays(reader: DemoHealth(), store: store)
        try await health.sync([.steps], now: .now)
        let steps = try await store.days(from: .appleHealth)
        #expect(steps.count > 300 && steps.allSatisfy { $0.sleep == nil && $0.steps != nil })
        // One that is added later brings its whole history with it, and the first keeps its own.
        try await health.sync([.steps, .sleep], now: .now)
        let both = try await store.days(from: .appleHealth)
        #expect(both.filter { $0.steps != nil }.count == steps.count)
        #expect(both.filter { $0.sleep != nil }.count == body.days.filter { $0.sleep != nil }.count)
        // Given up for a while, it must not leave a gap when it is wanted again.
        try await health.sync([.sleep], now: .now)
        try await health.sync([.steps, .sleep], now: .now)
        #expect(try await store.days(from: .appleHealth) == both)
        #expect(try await store.days().isEmpty, "the source's own days are another matter")
        try await health.sync([], now: .now)
        #expect(try await store.days(from: .appleHealth).isEmpty)
        #expect(try await store.date(for: .health(.sleep)) == nil)
    }

    @Test func aMeasureWithoutPermissionIsAskedForFromTheStartAgain() async throws {
        let store = try ActivityStore()
        // Sleep was not allowed, which Health does not say: it only finds nothing.
        try await HealthDays(reader: Forgetful(missing: .sleep), store: store).sync([.steps, .sleep], now: .now)
        #expect(try await store.date(for: .health(.steps)) != nil)
        #expect(try await store.date(for: .health(.sleep)) == nil)
        try await HealthDays(reader: DemoHealth(), store: store).sync([.steps, .sleep], now: .now)
        #expect(try await store.days(from: .appleHealth).filter { $0.sleep != nil }.count == body.days.filter { $0.sleep != nil }.count)
    }
}

private struct Forgetful: HealthReader {
    var missing: RecoveryMeasure
    private var demo: DemoHealth { DemoHealth() }
    init(missing: RecoveryMeasure) { self.missing = missing }
    func requestAccess() {}
    func workouts(startingIn range: ClosedRange<Date>?) -> [HealthWorkout] { [] }
    func recording(of workout: HealthWorkout) -> Recording { demo.recording(of: workout) }
    func dateOfBirth() -> Date? { nil }
    func requestDays(_ measures: Set<RecoveryMeasure>) {}
    func days(in range: ClosedRange<Date>, _ measures: Set<RecoveryMeasure>) -> [DailyHealth] { demo.days(in: range, measures.subtracting([missing])) }
}
