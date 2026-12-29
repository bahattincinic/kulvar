import Foundation
import KulvarModel
import KulvarStorage
import Testing

@Suite struct BackupTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "kulvar-\(UUID().uuidString)")

    private func activity(_ id: Int64, _ name: String) -> Activity {
        let date = Date(timeIntervalSince1970: 1_798_272_000)  // 2026-12-26
        return Activity(id: id, name: name, typeKey: "cycling", start: date, localStart: date, duration: 1)
    }

    @Test func copiesOnceAndNeverDeletes() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try FileArchive(folder: root.appending(path: "archive"))
        let target = root.appending(path: "backup")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try archive.write(Data("fit".utf8), for: 7)
        let backup = BackupFolder(target)
        let activities = [activity(7, "Sella Ronda"), activity(8, "Not downloaded yet")]

        #expect(try backup.add(activities, from: archive) == 1)
        #expect(try backup.add([activity(7, "Renamed since")], from: archive) == 0)
        try archive.erase()
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path) == ["2026-12-26 Sella Ronda 7.fit"])
    }

    @Test func namesAreSafeForAnyDisk() {
        #expect(BackupFolder.fileName(for: activity(7, "10/10: hard?\nvery")) == "2026-12-26 10 10 hard very 7.fit")
        #expect(BackupFolder.fileName(for: activity(7, "")) == "2026-12-26 7.fit")
    }

    @Test func aFileMovedToICloudStillCounts() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try FileArchive(folder: root)
        try archive.write(Data(), for: 7)
        try Data().write(to: root.appending(path: ".2026-12-26 Sella Ronda 7.fit.icloud"))
        #expect(try BackupFolder(root).add([activity(7, "Sella Ronda")], from: archive) == 0)
    }
}
