import Foundation
import KulvarFIT
import KulvarModel
import Testing

@testable import KulvarStorage

struct TransferTests {
    private let root = URL.temporaryDirectory.appending(path: "transfer-\(UUID())")
    private var file: URL { root.appending(path: "Kulvar.kulvarbackup") }

    private func activity(_ id: Int64, _ name: String) -> Activity {
        Activity(id: id, name: name, typeKey: "running", start: .init(timeIntervalSince1970: Double(id)), localStart: .init(timeIntervalSince1970: Double(id)), duration: 60)
    }

    private func device(_ name: String) throws -> (store: ActivityStore, files: FileArchive) {
        (try ActivityStore(), try FileArchive(folder: root.appending(path: name)))
    }

    @Test func everythingArrivesOnAnotherDevice() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (old, new) = (try device("old"), try device("new"))
        let raw = Data(#"{"anything":300}"#.utf8)
        func record(_ activity: Activity) -> ActivityRecord {
            var readings = Readings()
            readings.cadence = 171
            return ActivityRecord(activity, raw: raw, bests: [Best(.time, 1000, 251.5)], readings: readings, revision: "3")
        }
        try await old.store.save([record(activity(1, "Dawn")), record(activity(2, "Dusk"))])
        let recording = Data((0..<5000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try old.files.write(recording, for: 1)
        try await old.store.setFileState(.downloaded, for: 1)
        let contents = TransferFile.Contents(made: .now, items: ["goal/1": #"{"target":5}"#, "note/ş": "ğ"], source: "garmin")
        try await TransferFile.write(contents, activities: old, to: file)

        let read = try TransferFile.read(file)
        #expect(read.items == contents.items)
        #expect(read.source == "garmin" && read.activityCount == 2)

        // The new device already has one of them, with a newer name.
        try await new.store.save([record(activity(2, "Renamed"))])
        #expect(try await TransferFile.addActivities(from: file, to: new.store, new.files) == 1)
        #expect(try await new.store.activities().map(\.name) == ["Renamed", "Dawn"])
        #expect(try await new.store.records().first { $0.activity.id == 1 } == record(activity(1, "Dawn")))
        #expect(new.files.read(1) == recording)
        #expect(try await new.store.pendingFiles() == [2])
        #expect(try await TransferFile.addActivities(from: file, to: new.store, new.files) == 0)
    }

    @Test func aFileWithoutActivitiesSaysSo() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let device = try device("a")
        try await TransferFile.write(.init(made: .now, items: [:]), to: file)
        #expect(try TransferFile.read(file).source == nil)
        #expect(try await TransferFile.addActivities(from: file, to: device.store, device.files) == 0)
    }

    @Test func otherFilesAndNewerFormatsAreRefused() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: file)
        #expect(throws: TransferFile.Failure.unreadable) { try TransferFile.read(file) }
        try ZipArchive.storing(Data(#"{"format":99}"#.utf8), as: "kulvar.json").write(to: file)
        #expect(throws: TransferFile.Failure.tooNew) { try TransferFile.read(file) }
    }

    @Test func theSystemsUnzipReadsWhatIsWritten() async throws {
        #if os(macOS)
            defer { try? FileManager.default.removeItem(at: root) }
            let device = try device("a")
            try await device.store.save([ActivityRecord(activity(1, "Dawn"))])
            try device.files.write(Data(repeating: 7, count: 300), for: 1)
            try await TransferFile.write(.init(made: .now, items: ["a": String(repeating: "b", count: 500)]), activities: device, to: file)
            let unzip = Process()
            unzip.executableURL = URL(filePath: "/usr/bin/unzip")
            unzip.arguments = ["-tqq", file.path]
            try unzip.run()
            unzip.waitUntilExit()
            #expect(unzip.terminationStatus == 0)
        #endif
    }
}
