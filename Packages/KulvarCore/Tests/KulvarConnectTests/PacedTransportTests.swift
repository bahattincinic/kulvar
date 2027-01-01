import Foundation
import KulvarConnect
import Testing

/// Takes its time, and knows how many requests were under way at once.
private actor SlowTransport: HTTPTransport {
    private(set) var sent: [String] = []
    private(set) var mostAtOnce = 0
    private(set) var times: [ContinuousClock.Instant] = []
    private var underWay = 0
    private var isHeld = false
    private let statuses: [String: [Int]]

    /// - Parameter statuses: What each path answers, one after the other. 200 after that.
    init(_ statuses: [String: [Int]] = [:]) { self.statuses = statuses }

    /// Answers nothing until `letGo`.
    func hold() { isHeld = true }
    func letGo() { isHeld = false }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let path = request.url!.path()
        let count = sent.count { $0 == path }
        sent.append(path)
        times.append(.now)
        underWay += 1
        mostAtOnce = max(mostAtOnce, underWay)
        defer { underWay -= 1 }
        repeat { try await Task.sleep(for: .milliseconds(30)) } while isHeld
        let status = statuses[path].flatMap { $0.indices.contains(count) ? $0[count] : nil } ?? 200
        return (Data(), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

private func request(_ path: String) -> URLRequest { URLRequest(url: URL(string: "https://example.com/\(path)")!) }

@Suite struct PacedTransportTests {
    @Test func sendsOneRequestAtATimeHoweverManyAsk() async throws {
        let slow = SlowTransport()
        let paced = PacedTransport(slow, pacing: .immediate)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<8 { group.addTask { _ = try await paced.send(request("\(index)")) } }
            try await group.waitForAll()
        }
        #expect(await slow.mostAtOnce == 1)
        #expect(await slow.sent.count == 8)
    }

    @Test func aFailureLetsTheNextOneThrough() async throws {
        let slow = SlowTransport(["/a": [404], "/b": [500, 500, 500]])
        let paced = PacedTransport(slow, pacing: .immediate)
        await #expect(throws: HTTPFailure.notFound) { try await paced.send(request("a")) }
        await #expect(throws: HTTPFailure.status(500)) { try await paced.send(request("b")) }
        _ = try await paced.send(request("c"))
        #expect(await slow.sent == ["/a", "/b", "/b", "/b", "/c"])
    }

    /// Whoever gives up while waiting leaves the line, and the others move up.
    @Test func oneThatIsCancelledWhileWaitingIsNeverSent() async throws {
        let slow = SlowTransport()
        await slow.hold()
        let paced = PacedTransport(slow, pacing: .immediate)
        let first = Task { try await paced.send(request("first")) }
        while await slow.sent.isEmpty { await Task.yield() }
        let second = Task { try await paced.send(request("second")) }
        try await Task.sleep(for: .milliseconds(5))
        let third = Task { try await paced.send(request("third")) }
        second.cancel()
        await #expect(throws: CancellationError.self) { try await second.value }
        await slow.letGo()
        _ = try await first.value
        _ = try await third.value
        #expect(await slow.sent == ["/first", "/third"])
    }

    /// A server that asks for a break means everyone.
    @Test func othersWaitWhileOneIsThrottled() async throws {
        let slow = SlowTransport(["/a": [429]])
        let paced = PacedTransport(slow, pacing: .init(interval: .zero, firstRetry: .milliseconds(60), retries: 2))
        async let a = paced.send(request("a"))
        while await slow.sent.isEmpty { await Task.yield() }
        async let b = paced.send(request("b"))
        _ = try await (a, b)
        let times = await slow.times
        #expect(times.count == 3)
        #expect(times[1] - times[0] >= .milliseconds(60))
    }

    /// Server trouble with one file must not hold up what someone is looking at.
    @Test func othersGoAheadWhileOneWaitsToTryAgain() async throws {
        let slow = SlowTransport(["/a": [500]])
        let paced = PacedTransport(slow, pacing: .init(interval: .zero, firstRetry: .milliseconds(300), retries: 2))
        async let a = paced.send(request("a"))
        while await slow.sent.isEmpty { await Task.yield() }
        async let b = paced.send(request("b"))
        _ = try await (a, b)
        #expect(await slow.sent == ["/a", "/b", "/a"])
    }

    @Test func oneThatIsCancelledUnderWayLetsTheNextThrough() async throws {
        let slow = SlowTransport()
        let paced = PacedTransport(slow, pacing: .immediate)
        let first = Task { try await paced.send(request("first")) }
        while await slow.sent.isEmpty { await Task.yield() }
        first.cancel()
        _ = try await paced.send(request("second"))
        await #expect(throws: CancellationError.self) { try await first.value }
        #expect(await slow.sent == ["/first", "/second"])
    }
}

/// In the login keychain of whoever runs it, under a name of its own. CI has none that is open.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["CI"] == nil)) struct KeychainTests {
    private let store = KeychainKeyStore(service: "app.kulvar.tests.\(UUID().uuidString)")

    @Test func aNewKeyTakesThePlaceOfTheOneBefore() throws {
        defer { try? store.delete() }
        #expect(try store.load() == nil)
        try store.save("one")
        try store.save("two")
        #expect(try store.load() == "two")
        try store.delete()
        try store.delete()
        #expect(try store.load() == nil)
    }
}
