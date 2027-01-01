import Foundation
import KulvarModel
import KulvarStats
import KulvarStorage
import Testing

@testable import Kulvar

/// Changing accounts must cost nobody their training.
@MainActor @Suite struct SessionTests {
    private let device = TestDevice()

    @Test func anAccountIsThereAgainAfterAStart() async throws {
        defer { device.cleanUp() }
        let count = try await device.connectedApp().training.activities.count
        let again = device.makeApp()
        await again.start()
        try await until { again.training.activities.count == count }
        #expect(again.sessions.phase == .ready)
        #expect(device.accountFolders.count == 1)
    }

    @Test func aRefusedKeyChangesNothing() async throws {
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        let (known, count) = (device.accounts.known, app.training.activities.count)
        await #expect(throws: (any Error).self) { try await app.sessions.connect(key: "wrong-key") }
        #expect(app.sessions.phase == .ready && app.training.activities.count == count)
        #expect(device.accounts.known == known && device.accountFolders.count == 1)
        #expect(try device.garminKeys.load() == "right-key")
    }

    @Test func aFolderThatCannotBeMadeChangesNothing() async throws {
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        let count = app.training.activities.count
        let others = device.folder.appending(path: "Accounts")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: others.path)
        await #expect(throws: (any Error).self) { try await app.sessions.connectPolarAtOnce() }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: others.path)
        #expect(app.sessions.source == .garmin && app.sessions.phase == .ready)
        #expect(app.training.activities.count == count)
        #expect(try device.polarKeys.load() == nil, "access to an account that is not used must not stay")
        #expect(try device.garminKeys.load() == "right-key")
    }

    @Test func aKeyThatCannotBeKeptChangesNothing() async throws {
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        let known = device.accounts.known
        device.garminKeys.refusesToSave = true
        await #expect(throws: (any Error).self) { try await app.sessions.connect(key: "another-key") }
        #expect(app.sessions.phase == .ready && !app.training.activities.isEmpty)
        #expect(device.accounts.known == known && device.accountFolders.count == 1)
    }

    @Test func switchingLeavesNothingOfTheFormerSource() async throws {
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        let former = try #require(device.accountFolders.first)
        app.personal.journal.change(app.training.activities[0]) { $0.note = "Kept" }
        try await app.sessions.connectPolarAtOnce()
        try await until { !app.training.activities.isEmpty && app.sessions.phase == .ready }
        #expect(app.sessions.source == .polar)
        #expect(device.accountFolders.count == 1 && device.accountFolders.first != former)
        #expect(try device.garminKeys.load() == nil)
        #expect(!device.accounts.hasLeftovers)
        #expect(device.exists("Journal.json"))
        // The note moved to the same workout under its new number.
        try await until { app.training.activities.contains { app.personal.journal.journal.note($0) == "Kept" } }
        // The details of a whole history take a while, and say nothing more here.
        await app.sync.stop()
    }

    /// As 0.9.1 left it: the files beside those made by hand, and a key but no word of an account.
    @Test func theFirstAccountStaysWhereItIs() async throws {
        defer { device.cleanUp() }
        try device.garminKeys.save("right-key")
        let first = Account(source: .garmin, folder: nil)
        do {
            let store = try ActivityStore(at: device.accounts.database(of: first), source: "garmin")
            let date = Date(timeIntervalSince1970: 1_000_000)
            try await store.save([ActivityRecord(Activity(id: 5, name: "Old", typeKey: "running", start: date, localStart: date, duration: 60))])
            try await store.set(.now, for: .lastFullSync)
            try await store.set(.now, for: .lastSync)
        }
        try Data("{}".utf8).write(to: device.folder.appending(path: "Notes of mine.txt"))
        let app = device.makeApp()
        await app.start()
        try await until { app.training.activities.contains { $0.id == 5 } }
        #expect(device.accounts.known == .account(first))

        try await app.sessions.connectPolarAtOnce()
        #expect(!device.exists("kulvar.sqlite") && !device.exists("kulvar.sqlite-wal") && !device.exists("FIT"))
        #expect(device.exists("Notes of mine.txt"))
        #expect(device.accountFolders.count == 1)
    }

    /// A change of sources that an older version did not finish left the training of the former one.
    @Test func trainingOfAnotherSourceIsNotTakenOver() async throws {
        defer { device.cleanUp() }
        try device.garminKeys.save("right-key")
        let first = Account(source: .garmin, folder: nil)
        _ = try ActivityStore(at: device.accounts.database(of: first), source: "polar")
        let app = device.makeApp()
        await app.start()
        try await until { !app.training.activities.isEmpty }
        #expect(device.accountFolders.count == 1 && !device.exists("kulvar.sqlite"))
    }

    /// The iPhone was not opened since it started. That is no reason to ask for the key again.
    @Test func aLockedKeychainIsNotASignedOutAccount() async throws {
        defer { device.cleanUp() }
        _ = try await device.connectedApp()
        device.garminKeys.isLocked = true
        let app = device.makeApp()
        await app.start()
        #expect(app.sessions.phase == .failed)
        device.garminKeys.isLocked = false
        app.cameForward()
        try await until { app.sessions.phase == .ready }
        #expect(!app.training.activities.isEmpty)
    }

    @Test func aFileThatCannotBeOpenedIsNotDeleted() async throws {
        defer { device.cleanUp() }
        _ = try await device.connectedApp()
        guard case .account(let account) = device.accounts.known else { throw TookTooLong() }
        for end in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: device.accounts.database(of: account).path + end) }
        try Data(repeating: 7, count: 9000).write(to: device.accounts.database(of: account))
        let app = device.makeApp()
        await app.start()
        #expect(app.sessions.phase == .failed)
        #expect(device.accounts.known == .account(account) && device.accountFolders.count == 1)
        // The way out: connecting again puts a new one in its place.
        app.sessions.giveUpOpening()
        try await app.sessions.connect(key: "right-key")
        try await until { !app.training.activities.isEmpty }
        #expect(device.accountFolders.count == 1 && device.accounts.known != .account(account))
    }

    @Test func disconnectingLeavesNothingAndStaysThatWay() async throws {
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        app.personal.goals.save(Goal(granularity: .week, metric: .duration, target: 3600))
        try await app.sessions.disconnect()
        #expect(app.sessions.phase == .needsKey && app.training.activities.isEmpty)
        #expect(device.accountFolders.isEmpty && device.widgets.digest == nil)
        #expect(try device.garminKeys.load() == nil)
        let again = device.makeApp()
        await again.start()
        #expect(again.sessions.phase == .needsKey)
        #expect(SavedList<Goal>.saved(in: device.place.settings).count == 1)
    }

    /// The Keychain did not answer, so a key is left. The next start takes it away.
    @Test func whatCouldNotBeDeletedGoesAtTheNextStart() async throws {
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        device.garminKeys.isLocked = true
        await #expect(throws: (any Error).self) { try await app.sessions.disconnect() }
        #expect(app.sessions.phase == .needsKey && device.accounts.hasLeftovers)
        device.garminKeys.isLocked = false
        let again = device.makeApp()
        await again.start()
        #expect(again.sessions.phase == .needsKey)
        #expect(try device.garminKeys.load() == nil)
        #expect(!device.accounts.hasLeftovers)
    }

    @Test func changesAtTheSameTimeGoOneByOne() async throws {
        defer { device.cleanUp() }
        let app = try await device.connectedApp()
        async let polar: Void = app.sessions.connectPolarAtOnce()
        async let garmin: Void = app.sessions.connect(key: "other-key")
        _ = try await (polar, garmin)
        try await until { app.sessions.phase == .ready && !app.training.activities.isEmpty }
        #expect(device.accountFolders.count == 1)
        guard case .account(let account) = device.accounts.known else { throw TookTooLong() }
        #expect(account.source == app.sessions.source)
        #expect(try (device.garminKeys.load() != nil) == (account.source == .garmin))
        #expect(try (device.polarKeys.load() != nil) == (account.source == .polar))
        try await app.sessions.disconnect()
        #expect(device.accountFolders.isEmpty)
    }

    @Test func aSyncEndsBeforeItsAccountGoes() async throws {
        defer { device.cleanUp() }
        let app = device.makeApp(delay: .milliseconds(40))
        try await app.sessions.connect(key: "right-key")
        #expect(app.sync.isRunning)
        try await app.sessions.disconnect()
        #expect(!app.sync.isRunning && app.sync.status == .idle && app.sync.lastSync == nil)
        #expect(app.training.activities.isEmpty && device.widgets.digest == nil)
        let writes = device.widgets.writes
        try await Task.sleep(for: .milliseconds(300))
        #expect(device.widgets.writes == writes && app.sessions.phase == .needsKey)
    }
}
