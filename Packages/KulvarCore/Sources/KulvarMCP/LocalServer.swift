import Foundation
import MCP
import Network

/// Answers MCP requests on this Mac's own address. Other computers cannot reach it, and every request needs the key.
///
/// One request per connection and plain bodies only: that is all an MCP client sends, and it keeps this small.
public actor LocalServer {
    private static let largestRequest = 1 << 20
    private static let longestWait = Duration.seconds(30)

    private let port: UInt16
    private let key: @Sendable () async -> String?
    private let server: Server
    private let transport: StatelessHTTPServerTransport
    private var listener: NWListener?

    /// `key` is asked for every request. Nil turns everyone away.
    public init(port: UInt16, server: Server, key: @escaping @Sendable () async -> String?) {
        self.port = port
        self.server = server
        self.key = key
        transport = StatelessHTTPServerTransport(validators: [
            // Keeps web pages from reaching in through the browser.
            OriginValidator.localhost(port: Int(port)), AcceptHeaderValidator(mode: .requiresJSON), ContentTypeValidator(),
            ProtocolVersionValidator(),
        ])
    }

    /// Returns once requests are answered, and throws when the port is taken.
    public func start() async throws {
        try await server.start(transport: transport)
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters)
        self.listener = listener
        listener.newConnectionHandler = { connection in Task { await self.serve(connection) } }
        let states = AsyncStream<NWListener.State> { continuation in
            listener.stateUpdateHandler = { continuation.yield($0) }
        }
        listener.start(queue: .global())
        for await state in states {
            switch state {
            case .ready: return
            case .failed(let error), .waiting(let error):
                await stop()
                throw error
            case .cancelled: throw CancellationError()
            default: continue
            }
        }
    }

    public func stop() async {
        listener?.cancel()
        listener = nil
        await server.stop()
    }

    private func serve(_ connection: NWConnection) async {
        connection.start(queue: .global())
        let timeout = Task {
            try await Task.sleep(for: Self.longestWait)
            connection.cancel()
        }
        let response: HTTPResponse
        do {
            guard let request = try await read(from: connection) else {
                timeout.cancel()
                return connection.cancel()
            }
            timeout.cancel()
            response = await answer(request)
        } catch let problem as BadRequest {
            timeout.cancel()
            response = .error(statusCode: problem.status, .invalidRequest(problem.reason))
        } catch {
            timeout.cancel()
            return connection.cancel()
        }
        await write(response, to: connection)
    }

    private func answer(_ request: HTTPRequest) async -> HTTPResponse {
        guard request.path == "/mcp" else { return .error(statusCode: 404, .invalidRequest("Not found")) }
        let given = request.value(forHeader: "Authorization") ?? ""
        guard let key = await key(), Self.isEqual(given, "Bearer \(key)") else {
            return .error(statusCode: 401, .invalidRequest(Refusal.wrongKey.errorDescription!))
        }
        return await transport.handleRequest(request)
    }

    /// Takes the same time wherever the first difference is, so the key cannot be guessed letter by letter.
    static func isEqual(_ left: String, _ right: String) -> Bool {
        let (left, right) = (Array(left.utf8), Array(right.utf8))
        guard left.count == right.count else { return false }
        return zip(left, right).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    // MARK: - HTTP

    private struct BadRequest: Error {
        var status: Int
        var reason: String
    }

    private func read(from connection: NWConnection) async throws -> HTTPRequest? {
        var data = Data()
        let blank = Data("\r\n\r\n".utf8)
        var head: (fields: [(String, String)], method: String, path: String, bodyStart: Int, length: Int)?
        while true {
            if head == nil, let end = data.range(of: blank) {
                var lines = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
                let first = lines.removeFirst().split(separator: " ")
                guard first.count == 3 else { throw BadRequest(status: 400, reason: "Not HTTP") }
                let fields = try lines.map { line in
                    guard let colon = line.firstIndex(of: ":") else { throw BadRequest(status: 400, reason: "Bad header") }
                    return (String(line[..<colon]), line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
                }
                func values(_ name: String) -> [String] { fields.filter { $0.0.lowercased() == name }.map(\.1) }
                guard values("transfer-encoding").isEmpty else { throw BadRequest(status: 411, reason: "Send Content-Length") }
                let lengths = values("content-length")
                guard lengths.count <= 1, let length = Int(lengths.first ?? "0"), length >= 0 else {
                    throw BadRequest(status: 400, reason: "Bad Content-Length")
                }
                guard length <= Self.largestRequest else { throw BadRequest(status: 413, reason: "Too large") }
                if values("expect").contains(where: { $0.lowercased() == "100-continue" }) {
                    try await send(Data("HTTP/1.1 100 Continue\r\n\r\n".utf8), to: connection)
                }
                head = (
                    fields, String(first[0]), String(first[1].split(separator: "?").first ?? ""), end.upperBound, length
                )
            }
            if let head, data.count - head.bodyStart >= head.length {
                let body = data[head.bodyStart..<(head.bodyStart + head.length)]
                return HTTPRequest(
                    method: head.method, headerFields: head.fields, body: body.isEmpty ? nil : Data(body), path: head.path)
            }
            guard data.count <= Self.largestRequest + 65_536 else { throw BadRequest(status: 413, reason: "Too large") }
            guard let more = try await receive(from: connection) else { return nil }
            data.append(more)
        }
    }

    private func receive(from connection: NWConnection) async throws -> Data? {
        try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: data) }
            }
        }
    }

    private func send(_ data: Data, to connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(
                content: data,
                completion: .contentProcessed { error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                })
        }
    }

    private func write(_ response: HTTPResponse, to connection: NWConnection) async {
        var headers = response.headers.filter { !["content-length", "connection"].contains($0.key.lowercased()) }
        headers["Connection"] = "close"
        if case .data(let data) = response.body { headers["Content-Length"] = "\(data.count)" }
        if case .empty = response.body { headers["Content-Length"] = "0" }
        let head =
            "HTTP/1.1 \(response.statusCode) \(HTTPURLResponse.localizedString(forStatusCode: response.statusCode))\r\n"
            + headers.map { "\($0.key): \($0.value)\r\n" }.joined() + "\r\n"
        do {
            try await send(Data(head.utf8), to: connection)
            switch response.body {
            case .data(let data): try await send(data, to: connection)
            // Ends with the connection, which is why no length is given.
            case .stream(let events): for try await chunk in events { try await send(chunk, to: connection) }
            default: break
            }
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .idempotent)
        } catch {}
        connection.cancel()
    }
}
