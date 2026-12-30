import Foundation

/// What a server answered when it was not what was asked for.
public enum HTTPFailure: Error, Equatable {
    case notFound
    /// Still throttled after every retry.
    case rateLimited
    case status(Int)
}

/// Sends one request at a time with a pause between them, and retries throttling, server trouble and dropped
/// connections with growing pauses.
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

    public init(_ transport: any HTTPTransport, pacing: Pacing) {
        self.transport = transport
        self.pacing = pacing
    }

    /// The body of a successful answer. Without `retries` only one attempt is made.
    public func send(_ request: URLRequest, retries: Bool = true) async throws -> Data {
        let last = retries ? pacing.retries : 0
        var wait = pacing.firstRetry
        for attempt in 0...last {
            try await takeTurn()
            let (data, response): (Data, HTTPURLResponse)
            do {
                (data, response) = try await transport.send(request)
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
                try await Task.sleep(for: asked.map { .seconds(min($0, 600)) } ?? wait)
                wait *= 2
            default: throw HTTPFailure.status(response.statusCode)
            }
        }
        throw HTTPFailure.rateLimited
    }

    /// Reserves the next slot before sleeping, so overlapping callers line up behind each other.
    private func takeTurn() async throws {
        let slot = max(nextRequest, .now)
        nextRequest = slot + pacing.interval
        try await Task.sleep(until: slot, clock: .continuous)
    }
}
