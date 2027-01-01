import Foundation
import Testing

@testable import Kulvar

@MainActor @Suite struct PublishingTests {
    /// The digest was on its way to a slow disk when the person disconnected.
    @Test func nothingIsWrittenForAnAccountThatIsGone() async throws {
        let device = TestDevice(widgets: TestWidgets(pause: 0.2))
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        for _ in 0..<3 { Task { await app.widgets.update() } }
        await Task.yield()
        try await app.sessions.disconnect()
        #expect(device.widgets.digest == nil)
        try await Task.sleep(for: .seconds(1))
        #expect(device.widgets.digest == nil)
    }

    /// It was still being put together then.
    @Test func aDigestFromBeforeIsThrownAway() async throws {
        let device = TestDevice()
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        for _ in 0..<20 {
            app.widgets.open(try #require(app.sessions.session))
            let update = Task { await app.widgets.update() }
            await Task.yield()
            await app.widgets.close()
            await update.value
            #expect(device.widgets.digest == nil)
        }
    }

    @Test func workInALineEndsAsAWhole() async {
        let line = WorkLine()
        var done: [Int] = []
        for number in 0..<3 {
            line.add {
                do {
                    try await Task.sleep(for: .seconds(60))
                    done.append(number)
                } catch {}
            }
        }
        await line.stop()
        #expect(done.isEmpty)
        line.add { done.append(9) }
        await line.finish()
        #expect(done == [9])
    }

    @Test func backgroundWorkEndsWithItsTask() async {
        let task = Task { try await inBackground { try await Task.sleep(for: .seconds(60)) } }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
