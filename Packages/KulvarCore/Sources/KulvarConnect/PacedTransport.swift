import Foundation

/// What a server answered when it was not what was asked for.
public enum HTTPFailure: Error, Equatable {
    case notFound
    /// Still throttled after every retry.
    case rateLimited
    case status(Int)
}

/// Sends one request at a time with a pause between them, and retries throttling, server trouble and dropped
/// connections with growing pauses. Between its attempts a request lets others go ahead.
public actor PacedTransport {
    public struct Pacing: Sendable {
        public var interval: Duration
        public var firstRetry: Duration
        public var retries: Int

        public init(interval: Duration, firstRetry: Duration, retries: Int) {
            self.interval = interval
            self.firstRetry = firstRetry
            self.retries = retries
        }

        public static let polite = Pacing(interval: .seconds(1), firstRetry: .seconds(5), retries: 5)
        public static let immediate = Pacing(interval: .zero, firstRetry: .zero, retries: 2)
    }

    private let transport: any HTTPTransport
    private let pacing: Pacing
    private var nextRequest = ContinuousClock.now
    private var isSending = false
    private var line: [(id: UUID, turn: CheckedContinuation<Void, any Error>)] = []

    public init(_ transport: any HTTPTransport, pacing: Pacing) {
        self.transport = transport
        self.pacing = pacing
    }

    /// The body of a successful answer. Without `retries` only one attempt is made.
    public func send(_ request: URLRequest, retries: Bool = true) async throws -> Data {
        let last = retries ? pacing.retries : 0
        var wait = pacing.firstRetry
        for attempt in 0...last {
            let (data, response): (Data, HTTPURLResponse)
            do {
                (data, response) = try await sendInTurn(request)
            } catch let error as URLError where error.code == .networkConnectionLost && attempt < last {
                // What a computer that slept in the middle of a request wakes up to.
                try await Task.sleep(for: wait)
                wait *= 2
                continue
            }
            switch response.statusCode {
            case 200..<300: return data
            case 404: throw HTTPFailure.notFound
            case 429, 500...599:
                guard attempt < last else {
                    throw response.statusCode == 429 ? HTTPFailure.rateLimited : .status(response.statusCode)
                }
                let asked = response.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
                let pause = asked.map { .seconds(min($0, 600)) } ?? wait
                // Asked for a break, nobody sends anything. Trouble with one request is its own.
                if response.statusCode == 429 { nextRequest = max(nextRequest, .now + pause) }
                try await Task.sleep(for: pause)
                wait *= 2
            default: throw HTTPFailure.status(response.statusCode)
            }
        }
        throw HTTPFailure.rateLimited
    }

    /// One attempt, with the line to itself until the answer is there.
    private func sendInTurn(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await takeTurn()
        defer { passTurn() }
        // Again when the break became longer in the meantime.
        while nextRequest > .now { try await Task.sleep(until: nextRequest, clock: .continuous) }
        try Task.checkCancellation()
        nextRequest = .now + pacing.interval
        return try await transport.send(request)
    }

    // MARK: - The line

    // An actor lets others in at every `await`, so being one is not enough to send one request at a time.

    private func takeTurn() async throws {
        try Task.checkCancellation()
        guard isSending else {
            isSending = true
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    line.append((id, continuation))
                }
            }
        } onCancel: {
            Task { await self.leave(id) }
        }
    }

    private func passTurn() {
        if line.isEmpty { isSending = false } else { line.removeFirst().turn.resume() }
    }

    /// Finds nobody when the turn came just before. That request then ends by itself.
    private func leave(_ id: UUID) {
        guard let index = line.firstIndex(where: { $0.id == id }) else { return }
        line.remove(at: index).turn.resume(throwing: CancellationError())
    }
}
