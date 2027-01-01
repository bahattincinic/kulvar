import Foundation
import KulvarStorage
import Observation

/// Keeps what a person made by hand the same on their devices, through their own iCloud. Off until it is turned on.
///
/// Neither the database nor any activity is put there: every device reads those from where they were recorded.
@MainActor @Observable
final class CloudSync {
    enum Status: Equatable { case waiting, done(Date), noAccount, failed }

    enum Place {
        case container
        /// Instead of iCloud, for tests. Nothing is remembered then.
        case folder(URL)
    }

    private struct Memory: Codable {
        var device = UUID()
        /// Nil until this device has joined the others.
        var ledger: Ledger?
    }

    private(set) var isOn: Bool
    private(set) var status = Status.waiting
    /// What is on this device. Nil without a session.
    @ObservationIgnored var data: () -> PersonalData? = { nil }
    /// The demo's items are invented.
    @ObservationIgnored var isDemo: () -> Bool = { false }

    private let place: Place
    @ObservationIgnored private var memory = Memory()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var isAskedAgain = false
    @ObservationIgnored private var query: NSMetadataQuery?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    private static let storageKey = "cloudSync"
    @ObservationIgnored private let file: SavedFile<Memory>
    private let settings: UserDefaults
    private nonisolated static var container: String? {
        (Bundle.main.object(forInfoDictionaryKey: "KulvarCloud") as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    init(_ place: Place, _ personal: PersonalPlace) {
        self.place = place
        settings = personal.settings
        file = SavedFile(name: "Sync.json", in: personal.folder)
        switch place {
        case .container:
            isOn = Self.container != nil && settings.bool(forKey: Self.storageKey)
            memory = file.read() ?? Memory()
        case .folder: isOn = false
        }
    }

    /// Builds without the entitlement have no iCloud to offer. Nor does the demo, whose items are invented.
    var isOffered: Bool {
        switch place {
        case .container: Self.container != nil && !isDemo()
        case .folder: true
        }
    }

    private var isReady: Bool { isOn && isOffered && data() != nil }

    // MARK: - On and off

    func turnOn() {
        isOn = true
        remember()
        start()
    }

    func turnOff() {
        isOn = false
        remember()
        stop()
    }

    /// Turns it off here and deletes what every device put in iCloud. What is on the devices stays.
    func deleteFromCloud() async throws {
        turnOff()
        await task?.value
        guard let folder = await folder() else { throw CocoaError(.ubiquitousFileUnavailable) }
        let shared = SharedFolder(folder, device: memory.device)
        try await inBackground { try shared.erase() }
        memory.ledger = nil
        _ = save()
    }

    /// To be called when a session opens.
    func start() {
        guard isReady else { return stop() }
        status = .waiting
        // iCloud first has to say what it has. A device that joins before that would not see the others.
        if case .container = place { watch() } else { changed() }
    }

    private func stop() {
        query?.stop()
        query = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
    }

    private func watch() {
        guard query == nil else { return changed() }
        guard FileManager.default.ubiquityIdentityToken != nil else { return status = .noAccount }
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        query.predicate = NSPredicate(format: "%K LIKE %@", NSMetadataItemFSNameKey, "*.\(SharedFolder.fileExtension)")
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            observers.append(
                NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.changed() }
                })
        }
        self.query = query
        query.start()
    }

    // MARK: - Syncing

    /// Something changed, here or elsewhere. Many changes in a row make one pass.
    func changed() {
        guard isReady else { return }
        if case .container = place {
            if query == nil { return start() }
            if query?.isGathering == true { return }
        }
        guard task == nil else { return isAskedAgain = true }
        task = Task {
            repeat {
                isAskedAgain = false
                try? await Task.sleep(for: .seconds(1))
                do { try await pass() } catch { status = .failed }
            } while isAskedAgain && isReady
            task = nil
        }
    }

    private func pass() async throws {
        guard isReady else { return }
        guard let folder = await folder() else { return status = .noAccount }
        let shared = SharedFolder(folder, device: memory.device)
        let contents = try await inBackground { try shared.read() }
        // Turned off, or in the demo by now. From here to the end of `apply` nothing else can run.
        guard isReady, let data = data() else { return }
        let isJoining = memory.ledger == nil
        // It would take what is still on its way for something nobody has. iCloud says when it is here.
        if isJoining, contents.missing > 0 { return status = .waiting }

        var others = Ledger()
        for ledger in contents.ledgers { others.merge(ledger) }
        var ledger = memory.ledger ?? Ledger()
        if isJoining { data.removeTwins(of: others.values) }
        // Nobody knows how old the items of a device that joins are, so the others' versions of them count.
        ledger.record(
            data.items(known: isJoining ? others.values : ledger.values), now: isJoining ? .distantPast : .now,
            known: PersonalData.normalized, mayBeDeleted: data.mayBeDeleted)
        ledger.merge(others)
        data.apply(ledger.values, deletesOthers: true)
        if memory.ledger != ledger {
            memory.ledger = ledger
            // Unwritten, it would take the next start for a device that joins. Better to try again with the next change.
            guard save() else { return status = .failed }
        }
        try await inBackground { [ledger] in try shared.write(ledger) }
        status = .done(.now)
    }

    private func folder() async -> URL? {
        switch place {
        case .folder(let url): url
        case .container:
            // The first call can take a while.
            await inBackground {
                FileManager.default.url(forUbiquityContainerIdentifier: Self.container)?.appending(path: "Sync")
            }
        }
    }

    private func remember() {
        if case .container = place { settings.set(isOn, forKey: Self.storageKey) }
    }

    private func save() -> Bool {
        if case .container = place { file.write(memory) } else { true }
    }
}
