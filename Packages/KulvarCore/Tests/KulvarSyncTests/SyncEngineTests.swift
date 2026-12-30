import Foundation
import KulvarFIT
import KulvarConnect
import KulvarGarmin
import KulvarModel
import KulvarStorage
import KulvarSync
import Testing

private let now = Date(timeIntervalSince1970: 1_790_000_000)

/// A tiny Garmin whose contents can change between syncs. One activity a day, counted back from now.
private actor FakeGarmin: HTTPTransport {
    var daysAgo: [Int]
    var hiddenFromList: Set<Int> = []
    var failListAt: Int?
    var refusedFiles: Set<Int> = []
    var offlineAfter: Int?
    private(set) var listRequests = 0
    private(set) var downloads: [String] = []

    init(days: Range<Int>) { daysAgo = Array(days) }

    func remove(_ day: Int) { daysAgo.removeAll { $0 == day } }
    func hide(_ day: Int) { hiddenFromList.insert(day) }
    func refuse(_ files: Set<Int>) { refusedFiles = files }
    func goOffline(afterDownloads count: Int?) { offlineAfter = count }
    func fail(at offset: Int?) { failListAt = offset }

    func send(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        func answer(_ status: Int, _ body: Data = Data()) -> (Data, HTTPURLResponse) {
            (body, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        if request.httpMethod == "POST" { return answer(200, Data("e30.eyJleHAiOjQxMDI0NDQ4MDB9.x".utf8)) }
        if url.path().hasSuffix("search/activities") {
            listRequests += 1
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
            let start = Int(query[0].value!)!
            if start == failListAt { throw URLError(.networkConnectionLost) }
            let days = daysAgo.filter { !hiddenFromList.contains($0) }.dropFirst(start).prefix(100)
            let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
                .dateTimeSeparator(.space).time(includingFractionalSeconds: false)
            let items = days.map { day -> [String: Any] in
                let date = now.addingTimeInterval(-86_400 * Double(day)).formatted(style)
                return [
                    "activityId": day + 1, "activityName": "Day \(day)",
                    "activityType": ["typeKey": "running"], "startTimeGMT": date, "startTimeLocal": date,
                ]
            }
            return answer(200, try JSONSerialization.data(withJSONObject: items))
        }
        let id = Int(url.lastPathComponent)!
        guard daysAgo.contains(id - 1) else { return answer(404) }
        guard url.path().contains("download") else { return answer(200, Data("{}".utf8)) }
        if let offlineAfter, downloads.count >= offlineAfter { throw URLError(.notConnectedToInternet) }
        if refusedFiles.contains(id) { return answer(500) }
        downloads.append(url.lastPathComponent)
        if id == 2 { return answer(404) }  // typed in by hand: no file
        let track = Track(samples: [.init(time: now, heartRate: 100 + Double(id))])
        return answer(200, ZipArchive.storing(FITWriter.data(for: track), as: "a.fit"))
    }
}

private actor Steps {
    private(set) var all: [String] = []
    func add(_ done: Int, of total: Int) { all.append("\(done)/\(total)") }
}

private struct Fixture {
    let garmin: FakeGarmin
    let store: ActivityStore
    let engine: SyncEngine

    init(days: Range<Int>) throws {
        garmin = FakeGarmin(days: days)
        store = try ActivityStore()
        let folder = FileManager.default.temporaryDirectory.appending(path: "kulvar-\(UUID().uuidString)")
        engine = SyncEngine(
            client: GarminClient(apiKey: "k", transport: garmin, pacing: .immediate), store: store,
            files: try FileArchive(folder: folder))
    }
}

@Suite struct SyncEngineTests {
    @Test func firstSyncReadsAllHistory() async throws {
        let fixture = try Fixture(days: 0..<250)
        let summary = try await fixture.engine.syncActivities(now: now)
        #expect(summary == .init(added: 250, removed: 0))
        #expect(await fixture.garmin.listRequests == 3)
    }

    @Test func laterSyncsStopAfterTheRecentPages() async throws {
        let fixture = try Fixture(days: 0..<350)
        _ = try await fixture.engine.syncActivities(now: now)
        _ = try await fixture.engine.syncActivities(now: now)
        // 30 days back ends inside page 1; page 2 is the first that is entirely older.
        #expect(await fixture.garmin.listRequests == 4 + 2)
    }

    @Test func interruptedFirstSyncIsFinishedNextTime() async throws {
        let fixture = try Fixture(days: 0..<250)
        await fixture.garmin.fail(at: 200)
        await #expect(throws: URLError.self) { try await fixture.engine.syncActivities(now: now) }
        #expect(try await fixture.store.activities().count == 200)
        await fixture.garmin.fail(at: nil)
        #expect(try await fixture.engine.syncActivities(now: now).added == 50)
    }

    @Test func removesOnlyWhatGarminConfirmsIsGone() async throws {
        let fixture = try Fixture(days: 0..<40)
        _ = try await fixture.engine.syncActivities(now: now)
        await fixture.garmin.remove(3)
        await fixture.garmin.hide(5)
        #expect(try await fixture.engine.syncActivities(now: now).removed == 1)
        let ids = try await fixture.store.activities().map(\.id)
        #expect(!ids.contains(4) && ids.contains(6))
    }

    @Test func downloadsEachFileOnce() async throws {
        let fixture = try Fixture(days: 0..<4)
        _ = try await fixture.engine.syncActivities(now: now)
        try await fixture.engine.downloadFiles()
        try await fixture.engine.downloadFiles()
        #expect(await fixture.garmin.downloads == ["1", "2", "3", "4"])
        #expect(try await fixture.engine.track(for: 1)?.samples.first?.heartRate == 101)
        #expect(await fixture.garmin.downloads.count == 4, "a downloaded track is read from disk")
        #expect(try await fixture.engine.track(for: 2) == nil)
    }

    @Test func anInterruptedDownloadGoesOnAndCountsOn() async throws {
        let fixture = try Fixture(days: 2..<12)
        _ = try await fixture.engine.syncActivities(now: now)
        await fixture.garmin.goOffline(afterDownloads: 4)
        await #expect(throws: URLError.self) { try await fixture.engine.downloadFiles() }
        #expect(try await fixture.store.fileCounts() == .init(downloaded: 4, pending: 6))

        await fixture.garmin.goOffline(afterDownloads: nil)
        let steps = Steps()
        try await fixture.engine.downloadFiles { await steps.add($0, of: $1) }
        #expect(await steps.all == (4...10).map { "\($0)/10" })
        #expect(await fixture.garmin.downloads == (3...12).map(String.init), "nothing is fetched twice")

        let none = Steps()
        try await fixture.engine.downloadFiles { await none.add($0, of: $1) }
        #expect(await none.all.isEmpty)
    }

    @Test func oneFileGarminCannotServeDoesNotStopTheRest() async throws {
        let fixture = try Fixture(days: 2..<8)
        _ = try await fixture.engine.syncActivities(now: now)
        await fixture.garmin.refuse([3])
        try await fixture.engine.downloadFiles()
        #expect(try await fixture.store.pendingFiles() == [3])
        await fixture.garmin.refuse([])
        try await fixture.engine.downloadFiles()
        #expect(try await fixture.store.pendingFiles().isEmpty)
    }

    @Test func aServerThatRefusesEveryFileEndsTheDownload() async throws {
        let fixture = try Fixture(days: 2..<8)
        _ = try await fixture.engine.syncActivities(now: now)
        await fixture.garmin.refuse(Set(1...20))
        await #expect(throws: GarminError.http(status: 500)) { try await fixture.engine.downloadFiles() }
        #expect(try await fixture.store.pendingFiles().count == 6)
    }
}
