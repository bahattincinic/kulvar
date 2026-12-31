import Foundation
import Testing

@testable import KulvarStorage

struct LedgerTests {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private func known(_: String, _ value: String) -> String? { value.hasPrefix("new:") ? nil : value.replacing(" ", with: "") }

    private func ledger(_ values: [String: String], at offset: Double = 0) -> Ledger {
        var ledger = Ledger()
        ledger.record(values, now: day.addingTimeInterval(offset), known: known)
        return ledger
    }

    @Test func theLaterChangeWinsOnBothSides() {
        var (mac, phone) = (ledger(["a": "1", "b": "1"]), Ledger())
        phone.merge(mac)
        mac.record(["a": "2", "b": "1"], now: day.addingTimeInterval(10), known: known)
        phone.record(["a": "3", "b": "4"], now: day.addingTimeInterval(20), known: known)
        let before = mac
        mac.merge(phone)
        phone.merge(before)
        #expect(mac == phone)
        #expect(mac.values == ["a": "3", "b": "4"])
    }

    @Test func aDeletionReachesTheOtherDeviceAndALaterEditOutlivesIt() {
        var (mac, phone) = (ledger(["a": "1", "b": "1"]), Ledger())
        phone.merge(mac)
        mac.record([:], now: day.addingTimeInterval(10), known: known)
        phone.record(["a": "1", "b": "2"], now: day.addingTimeInterval(20), known: known)
        phone.merge(mac)
        #expect(phone.values == ["b": "2"])
    }

    @Test func nothingChangesWhenNothingDid() {
        var ledger = ledger(["a": "1"])
        let before = ledger
        ledger.record(["a": "1"], now: day.addingTimeInterval(99), known: known)
        #expect(ledger == before)
    }

    @Test func anItemAnotherVersionWroteIsNotTakenForAChange() {
        var ledger = Ledger()
        ledger.merge(self.ledger(["a": "1 "]))
        let before = ledger
        // This version writes it without the space, and cannot read "b" at all.
        ledger.record(["a": "1"], now: day.addingTimeInterval(9), known: known)
        #expect(ledger == before)
        ledger.merge(self.ledger(["b": "new:x"]))
        ledger.record(["a": "1"], now: day.addingTimeInterval(9), known: known)
        #expect(ledger.values["b"] == "new:x")
    }

    @Test func whatABrokenFileLostIsNotDeleted() {
        var ledger = ledger(["race/1": "1", "goal/1": "1"])
        ledger.record([:], now: day.addingTimeInterval(9), known: known) { $0.hasPrefix("goal") }
        #expect(ledger.values == ["race/1": "1"])
    }

    @Test func aChangeCountsEvenWithAClockThatIsBehind() {
        var ledger = ledger(["a": "1"])
        ledger.record(["a": "2"], now: day.addingTimeInterval(-500), known: known)
        var other = self.ledger(["a": "1"])
        other.merge(ledger)
        #expect(other.values == ["a": "2"])
    }

    @Test func aDeviceThatJoinsTakesWhatIsThereAndAddsItsOwn() {
        var phone = Ledger()
        phone.record(["a": "old", "c": "mine"], now: .distantPast, known: known)
        phone.merge(ledger(["a": "1", "b": "2"]))
        #expect(phone.values == ["a": "1", "b": "2", "c": "mine"])
    }

    @Test func devicesReadEachOtherThroughAFolder() throws {
        let folder = URL.temporaryDirectory.appending(path: "shared-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let (mac, phone) = (SharedFolder(folder, device: UUID()), SharedFolder(folder, device: UUID()))
        #expect(try phone.read().ledgers.isEmpty)
        let made = ledger(["a": "1"])
        try mac.write(made)
        #expect(try mac.read().ledgers.isEmpty, "its own file is no news")
        #expect(try phone.read().ledgers == [made])
        try Data("nonsense".utf8).write(to: folder.appending(path: "x.\(SharedFolder.fileExtension)"))
        #expect(try phone.read().ledgers == [made])
        try phone.erase()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }
}
