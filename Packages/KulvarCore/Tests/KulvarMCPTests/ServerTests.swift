import Foundation
import KulvarDemo
import KulvarGarmin
import KulvarModel
import KulvarStats
import KulvarStorage
import KulvarSync
import MCP
import Testing

@testable import KulvarMCP

private let now = Date(timeIntervalSince1970: 1_790_000_000)

/// The demo athlete's history, synced once for all tests.
private let demo = Task {
    let store = try ActivityStore()
    let folder = FileManager.default.temporaryDirectory.appending(path: "kulvar-mcp-\(UUID().uuidString)")
    let engine = SyncEngine(
        client: GarminClient(apiKey: "demo", transport: DemoGarmin(now: now), pacing: .immediate), store: store,
        files: try FileArchive(folder: folder))
    _ = try await engine.syncActivities(now: now)
    return TrainingSource(
        store: store, goals: [Goal(granularity: .week, metric: .duration, target: 6 * 3600)],
        races: [
            Race(title: "Old race", on: now.addingTimeInterval(-86_400), kind: .tenK),
            Race(title: "Marathon", on: now.addingTimeInterval(12 * 86_400), kind: .marathon, goals: ["Under 3:30"]),
        ], isDemo: true, name: "Garmin",
        track: { try await engine.track(for: $0.id) })
}

private func makeServer(
    language: ViewLanguage = .en, source: @escaping @Sendable () async throws -> TrainingSource = { try await demo.value }
) async throws -> Server {
    try await TrainingServer.make(version: "1", language: language, now: { now }, source: source)
}

private func connect(_ server: Server) async throws -> Client {
    let (near, far) = InMemoryTransport.makePair()
    try await server.start(transport: far)
    let client = Client(name: "test", version: "1", capabilities: [.ui])
    try await client.connect(transport: near)
    return client
}

@Suite struct ServerTests {
    @Test func everyToolAnswersWithDataAndMostWithAView() async throws {
        let client = try await connect(try await makeServer())
        let tools = try await client.listTools().tools
        #expect(tools.count == 9)
        let activities = try await demo.value.store.activities()
        let ride = try #require(activities.first { $0.sport == .ride })
        for tool in tools {
            #expect(tool.annotations.readOnlyHint == true)
            let arguments: [String: Value] =
                tool.name.hasPrefix("get_activity") ? ["id": .int(Int(ride.id))] : [:]
            let result = try await client.callTool(name: tool.name, arguments: arguments)
            #expect(result.isError != true, "\(tool.name)")
            // What is read as text and as data must be the same.
            let text = try #require(result.content.first?.textValue)
            #expect(try JSONDecoder().decode(Value.self, from: Data(text.utf8)) == result.structuredContent)
            #expect((tool.ui?.resourceURI == TrainingServer.viewURI) == (result.meta?[Answer.viewKey] != nil), "\(tool.name)")
        }
        #expect(try await client.readAppResource(uri: TrainingServer.viewURI, listing: nil).html.contains("ui/initialize"))
    }

    @Test func namesTheRacesToCome() async throws {
        let client = try await connect(try await makeServer())
        let result = try await client.callTool(name: "get_training_overview", arguments: [:])
        let races = try #require(result.structuredContent?.objectValue?["coming_races"]?.arrayValue)
        #expect(races.map { $0.objectValue?["title"]?.stringValue } == ["Marathon"])
        #expect(races.first?.objectValue?["days_left"]?.intValue == 12)
    }

    @Test func neverSaysWhereAnActivityWas() async throws {
        let client = try await connect(try await makeServer())
        let source = try await demo.value
        let activities = try await source.store.activities()
        let run = try #require(activities.first { $0.typeKey == "running" })
        let track = try #require(try await source.track(run))
        let place = try #require(track.samples.first { $0.latitude != nil })
        for name in ["get_activity", "get_activity_samples"] {
            let result = try await client.callTool(name: name, arguments: ["id": .int(Int(run.id))])
            let everything = String(decoding: try JSONEncoder().encode(result), as: UTF8.self)
            #expect(!everything.contains(String(format: "%.3f", place.latitude!)))
            #expect(!everything.contains(String(format: "%.3f", place.longitude!)))
            #expect(!everything.lowercased().contains("latitude"))
        }
        let shape = Toolbox.shape(of: TrackProfile(track).points)
        #expect(shape.allSatisfy { $0[0] >= 0 && $0[0] <= 1 && $0[1] >= 0 && $0[1] <= 1 })
    }

    @Test func volumeAddsUpToWhatTheAppShows() async throws {
        let client = try await connect(try await makeServer())
        let result = try await client.callTool(
            name: "get_volume", arguments: ["granularity": "month", "count": "3", "sport": "run"])
        let periods = try #require(result.structuredContent?.objectValue?["periods"]?.arrayValue)
        #expect(periods.count == 3)
        let activities = try await demo.value.store.activities().filter { $0.sport == .run }
        let expected = TrainingStats.totals(activities, in: Period(.month, containing: now).shifted(by: -1).interval)
        let total = try #require(periods[1].objectValue?["total"]?.objectValue)
        #expect(total["sessions"]?.intValue == expected.count)
        #expect(total["duration_s"]?.intValue == Int(expected.duration.rounded()))
    }

    @Test func samplesCanBeCutToAPart() async throws {
        let client = try await connect(try await makeServer())
        let activities = try await demo.value.store.activities()
        let ride = try #require(activities.first { $0.sport == .ride })
        let result = try await client.callTool(
            name: "get_activity_samples", arguments: ["id": .int(Int(ride.id)), "from_s": 600, "to_s": 1200, "points": 20])
        let column = result.structuredContent?.objectValue?["elapsed_s"]?.arrayValue
        let elapsed = try #require(column).compactMap(\.intValue)
        #expect((10...20).contains(elapsed.count))
        #expect(elapsed.allSatisfy { (600...1200).contains($0) })
    }

    @Test(
        arguments: [
            ("get_volume", ["granularity": "day"], "week, month, year"), ("get_volume", ["count": 0], "from 1 to 104"),
            ("list_activities", ["from": "yesterday"], "2026-12-29"), ("list_activities", ["town": "x"], "town"),
            ("get_activity", ["id": 1], "list_activities"), ("get_activity", [:], "id must be"),
        ] as [(String, [String: Value], String)])
    func explainsWhatIsWrong(tool: String, arguments: [String: Value], hint: String) async throws {
        let client = try await connect(try await makeServer())
        let result = try await client.callTool(name: tool, arguments: arguments)
        #expect(result.isError == true)
        #expect(result.content.first?.textValue?.contains(hint) == true, "\(result.content)")
    }

    @Test func viewsSpeakTurkishAndDataStaysEnglish() async throws {
        let client = try await connect(try await makeServer(language: .tr))
        let result = try await client.callTool(name: "get_form", arguments: [:])
        #expect(result.meta?[Answer.viewKey]?.objectValue?["tiles"]?.arrayValue?.first?.objectValue?["label"] == "Kondisyon")
        #expect(result.structuredContent?.objectValue?["today"]?.objectValue?["fitness"] != nil)
        #expect(try await client.listPrompts().prompts.count == 3)
    }

    @Test func accessCanBeTurnedOffWhileConnected() async throws {
        let isOn = Switch()
        let client = try await connect(
            try await makeServer {
                guard await isOn.value else { throw Refusal.turnedOff }
                return try await demo.value
            })
        #expect(try await client.callTool(name: "get_records", arguments: [:]).isError != true)
        await isOn.turnOff()
        let refused = try await client.callTool(name: "get_records", arguments: [:])
        #expect(refused.isError == true && refused.content.first?.textValue == Refusal.turnedOff.errorDescription)
    }
}

private actor Switch {
    var value = true
    func turnOff() { value = false }
}

@Suite(.serialized) struct LocalServerTests {
    private let port: UInt16 = 47_939

    private func post(_ body: String, key: String? = "secret", headers: [String: String] = [:]) async throws -> (Int, String) {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/mcp")!)
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if let key { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await URLSession.shared.data(for: request)
        return ((response as! HTTPURLResponse).statusCode, String(decoding: data, as: UTF8.self))
    }

    @Test func answersOnlyWithTheKeyAndOnlyLocalPages() async throws {
        let local = LocalServer(port: port, server: try await makeServer()) { "secret" }
        try await local.start()
        let list = #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#
        let hello = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}"#
        #expect(try await post(hello).1.contains("\"kulvar\""))
        let (status, body) = try await post(list)
        #expect(status == 200 && body.contains("get_training_overview"), "\(status) \(body.prefix(300))")
        #expect(try await post(list, key: nil).0 == 401)
        #expect(try await post(list, key: "secreT").0 == 401)
        #expect(try await post(list, headers: ["Origin": "https://example.com"]).0 == 403)

        // The official client, over the same door.
        let client = Client(name: "test", version: "1")
        try await client.connect(
            transport: HTTPClientTransport(
                endpoint: URL(string: "http://127.0.0.1:\(port)/mcp")!,
                requestModifier: { $0.setValue("Bearer secret", forHTTPHeaderField: "Authorization") }))
        #expect(try await client.callTool(name: "get_training_overview", arguments: [:]).isError != true)
        await client.disconnect()

        let second = LocalServer(port: port, server: try await makeServer()) { "secret" }
        await #expect(throws: (any Error).self) { try await second.start() }
        await local.stop()
    }
}
