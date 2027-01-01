import Foundation

/// The account in use, and the folder with its activities.
struct Account: Codable, Equatable, Sendable {
    var source: Source
    /// Nil for the first account of a Kulvar before 0.9.2, whose files lie beside those a person made by hand.
    var folder: String?
}

/// Says which account is in use, and where each has its files.
///
/// A new account gets a folder of its own before the old one is given up. One write to the settings then moves from one
/// to the other, so there is never a moment with half of each.
struct AccountFolders: Sendable {
    enum Known: Equatable {
        case account(Account)
        /// Somebody disconnected.
        case nobody
        /// Nothing was written down yet: a new installation, or one from before 0.9.2, which kept only the name of a
        /// source other than Garmin.
        case unrecorded(Source?)
    }

    private struct Record: Codable { var account: Account? }

    private let place: PersonalPlace
    private static let recordKey = "account"
    private static let formerKey = "source"
    private static let leftoversKey = "accountLeftovers"

    init(_ place: PersonalPlace) { self.place = place }

    var known: Known {
        guard let record = place.settings.data(forKey: Self.recordKey).flatMap({ try? JSONDecoder().decode(Record.self, from: $0) })
        else { return .unrecorded(place.settings.string(forKey: Self.formerKey).flatMap(Source.init)) }
        return record.account.map { .account($0) } ?? .nobody
    }

    func remember(_ account: Account?) throws {
        place.settings.set(try JSONEncoder().encode(Record(account: account)), forKey: Self.recordKey)
        place.settings.removeObject(forKey: Self.formerKey)
    }

    func makeAccount(_ source: Source) -> Account { Account(source: source, folder: UUID().uuidString) }

    private var others: URL { place.folder.appending(path: "Accounts") }
    func folder(of account: Account) -> URL { account.folder.map { others.appending(path: $0) } ?? place.folder }
    func database(of account: Account) -> URL { folder(of: account).appending(path: "kulvar.sqlite") }
    func files(of account: Account) -> URL { folder(of: account).appending(path: "FIT") }

    /// Set before a change of accounts and cleared once nothing is left of the former one. A change that was cut short
    /// is cleaned up at the next start.
    var hasLeftovers: Bool {
        get { place.settings.bool(forKey: Self.leftoversKey) }
        nonmutating set { place.settings.set(newValue, forKey: Self.leftoversKey) }
    }

    /// Deletes the activities of every account but one. Never touches what was made by hand.
    func deleteAll(but account: Account?) throws {
        let files = FileManager.default
        func delete(_ url: URL) throws { do { try files.removeItem(at: url) } catch CocoaError.fileNoSuchFile {} }
        if account == nil || account?.folder != nil {
            for name in ["kulvar.sqlite", "kulvar.sqlite-wal", "kulvar.sqlite-shm", "FIT"] { try delete(place.folder.appending(path: name)) }
        }
        let folders: [URL]
        do { folders = try files.contentsOfDirectory(at: others, includingPropertiesForKeys: nil) } catch CocoaError.fileReadNoSuchFile { return }
        for folder in folders where folder.lastPathComponent != account?.folder { try delete(folder) }
    }

    /// An iPhone's own backup goes to iCloud, where health data has no business. On a Mac the same mark would keep the
    /// folder out of Time Machine.
    func keepOutOfBackups() throws {
        #if os(iOS)
            try FileManager.default.createDirectory(at: place.folder, withIntermediateDirectories: true)
            var folder = place.folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        #endif
    }
}
