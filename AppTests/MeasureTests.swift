import Foundation
import KulvarModel
import KulvarStorage
import Testing

@testable import Kulvar

/// Sleep, steps and the like from Apple Health beside another training source.
@MainActor @Suite struct MeasureTests {
    private let device = TestDevice()

    private func settled(_ app: AppContainer) async { await app.body.finish() }

    @Test func aMeasureIsTakenFromAppleHealthAndGivenBack() async throws {
        defer { device.cleanUp() }
        device.hasHealth = true
        let app = try await device.connectedApp()
        app.body.setRecovery(true)
        await settled(app)
        let store = try #require(app.sessions.session?.store)
        let before = app.personal.body.days
        #expect(!before.isEmpty)
        #expect(try await store.days(from: .appleHealth).isEmpty, "nothing is read from there before it is chosen")

        app.body.take(.steps, fromHealth: true)
        await settled(app)
        let steps = try await store.days(from: .appleHealth)
        #expect(!steps.isEmpty && steps.allSatisfy { $0.sleep == nil })
        #expect(app.personal.body.days.contains { $0.sleep != nil && $0.steps != nil })

        app.body.take(.steps, fromHealth: false)
        await settled(app)
        #expect(try await store.days(from: .appleHealth).isEmpty)
        #expect(app.personal.body.days == before)

        app.body.take(.sleep, fromHealth: true)
        app.body.setRecovery(false)
        await settled(app)
        #expect(app.personal.body.days.isEmpty)
        #expect(try await store.days().isEmpty)
        #expect(try await store.days(from: .appleHealth).isEmpty)
    }

    /// Polar was connected for the training only. What comes from elsewhere needs nothing from it.
    @Test func choicesOutliveAChangeOfTheTrainingSource() async throws {
        defer { device.cleanUp() }
        device.hasHealth = true
        let app = try await device.connectedApp()
        app.body.setRecovery(true)
        for measure in [RecoveryMeasure.sleep, .variability, .steps] { app.body.take(measure, fromHealth: true) }
        await settled(app)
        try await app.sessions.connectPolarAtOnce()
        await app.sync.finish()
        await settled(app)
        #expect(app.sessions.source == .polar && app.body.measuresFromHealth == [.sleep, .variability, .steps])
        #expect(app.body.measuresFromSource.isEmpty)
        #expect(app.personal.body.problems.isEmpty)
        #expect(app.personal.body.days.contains { $0.sleep != nil && $0.steps != nil })
        #expect(app.personal.body.days.allSatisfy { $0.restingHeartRate == nil })

        app.body.take(.steps, fromHealth: false)
        await settled(app)
        #expect(app.personal.body.problems == [.needsPermission])
        #expect(app.personal.body.days.contains { $0.sleep != nil }, "a problem at one place leaves the other alone")
        await app.sync.stop()
    }

    /// The choice came with the settings of an iPhone, or from before the training moved to Apple Health.
    @Test func choicesWaitWhereThereIsNoAppleHealth() async throws {
        defer { device.cleanUp() }
        device.place.settings.set(["steps", "something newer"], forKey: "measuresFromAppleHealth")
        let app = try await device.connectedApp()
        app.body.setRecovery(true)
        await settled(app)
        #expect(app.personal.body.measuresFromHealth == [.steps])
        #expect(!app.body.canChooseHealth && app.body.measuresFromHealth.isEmpty)
        #expect(app.personal.body.days.contains { $0.steps != nil })
    }
}
