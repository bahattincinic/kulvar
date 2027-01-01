import Foundation
import KulvarConnect
import KulvarDemo
import KulvarGarmin
import KulvarHealth
import KulvarModel
import KulvarPolar
import KulvarStorage
import KulvarSync
import Observation

/// Who is connected. Connecting, switching and disconnecting go one at a time, and a new account is complete before the
/// one before it is given up: a wrong key or a full disk costs nobody their training.
@MainActor @Observable
final class SessionStore {
    enum Phase: Equatable {
        case loading, needsKey, ready
        /// One account is making way for another, or for none.
        case switching
        /// The training is there and could not be opened. Connecting again is no answer to that, so it is not asked for.
        case failed
    }

    /// What the rest of the app does when sessions come and go.
    struct Hooks {
        var opened: (Session) -> Void = { _ in }
        /// Returns once nothing uses the session any more.
        var stop: () async -> Void = {}
        var closed: (Session) async -> Void = { _ in }
        /// Reads on after access was renewed.
        var resumed: () -> Void = {}
        /// What Polar has to be asked for besides the training.
        var polarExtras: () -> PolarSignIn.Extras = { [] }
    }

    private(set) var phase = Phase.loading
    private(set) var session: Session?
    @ObservationIgnored var hooks = Hooks()

    private let outside: Dependencies
    private let changes = WorkLine()

    init(_ outside: Dependencies) { self.outside = outside }

    var isDemo: Bool { session?.isDemo ?? false }
    var source: Source { session?.source ?? .garmin }

    /// Where else the training can come from on this device. The demo stands for no source, so there it is all of them.
    var otherSources: [Source] {
        Source.available.filter { $0 != source || isDemo && !outside.launch.usesDemoServer }
    }

    /// To be called once the activities are on screen.
    func showedActivities() { if session != nil { phase = .ready } }

    // MARK: - Starting

    func start() async {
        try? await alone { [self] in
            guard session == nil, phase == .loading || phase == .failed else { return }
            if outside.launch.startsInDemo { return openDemo() }
            guard let accounts = outside.accounts else { return phase = .needsKey }
            do {
                try reopen(accounts)
            } catch { phase = .failed }
            // What a change that was cut short left behind. Worth another try at the next start.
            if accounts.hasLeftovers, phase != .failed { try? cleanUp(accounts) }
        }
    }

    private func reopen(_ accounts: AccountFolders) throws {
        let account: Account
        switch accounts.known {
        case .nobody: return phase = .needsKey
        case .account(let known): account = known
        case .unrecorded(let source): account = Account(source: source ?? .garmin, folder: nil)
        }
        guard let access = try access(to: account.source) else { return phase = .needsKey }
        do {
            let session = try Session(access, of: account, in: accounts)
            if accounts.known != .account(account) { try accounts.remember(account) }
            open(session)
        } catch is ActivityStore.OtherSource {
            // A change of sources in an older version was cut short. What is there belongs to the former one.
            let fresh = accounts.makeAccount(account.source)
            let session = try Session(access, of: fresh, in: accounts)
            accounts.hasLeftovers = true
            try accounts.remember(fresh)
            open(session)
        }
    }

    /// Nil when nobody is connected to the source. Throws when that cannot be told, as with a locked Keychain.
    private func access(to source: Source) throws -> Session.Access? {
        switch source {
        case .garmin: try outside.garminKeys.load().map { .garmin(outside.garmin($0)) }
        case .polar: try outside.polarKeys.load().map { .polar(outside.polar($0, outside.polarKeys)) }
        case .health: outside.health.map { .health($0()) }
        }
    }

    /// Shows the ways to connect although there is training that cannot be opened. It stays until another is connected.
    func giveUpOpening() { if phase == .failed { phase = .needsKey } }

    // MARK: - Connecting

    /// Checks the key with Garmin before keeping it, and before giving up the source in use.
    func connect(key: String) async throws {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let client = outside.garmin(key)
        try await client.checkKey()
        try await take(.garmin(client)) { [outside] in try outside.garminKeys.save(key) }
    }

    /// Connects with the person's own Polar client. `ask` shows Polar's permission page and gives back where it led.
    func connectPolar(clientID: String, secret: String, ask: (URL) async throws -> URL) async throws {
        let credentials = PolarCredentials(
            clientID: clientID.trimmingCharacters(in: .whitespacesAndNewlines),
            clientSecret: secret.trimmingCharacters(in: .whitespacesAndNewlines))
        // It keeps its access itself, as soon as Polar has given it.
        let client = outside.polar(credentials, outside.polarKeys)
        try await client.signIn(code: try await polarCode(credentials, ask))
        try await take(.polar(client)) {}
    }

    private func polarCode(_ credentials: PolarCredentials, _ ask: (URL) async throws -> URL) async throws -> String {
        let extras = hooks.polarExtras()
        if outside.launch.usesDemoServer { return extras.isEmpty ? DemoPolar.code : DemoPolar.codeWithExtras }
        let page = PolarSignIn(clientID: credentials.clientID, extras: extras)
        return try page.code(from: await ask(page.url))
    }

    /// Asks Polar for what was turned on after it was connected. Nothing that is on this device is read again.
    func allowMoreOfPolar(ask: (URL) async throws -> URL) async throws {
        guard source == .polar, session != nil, let credentials = try outside.polarKeys.load() else { throw SyncFailure.invalidKey }
        let code = try await polarCode(credentials, ask)
        try await alone { [self] in
            guard let session, session.source == .polar else { throw SyncFailure.invalidKey }
            // The access there is now ends with the new one, so nothing may be using it.
            await hooks.stop()
            defer { hooks.resumed() }
            let client = outside.polar(credentials, outside.polarKeys)
            try await client.signIn(code: code)
            // The same store, so everything on screen can stay.
            self.session = session.with(.polar(client))
        }
    }

    /// Asks for permission first. iOS does not say what the answer was, so an empty list is explained later.
    func connectHealth() async throws {
        guard let reader = outside.health?() else { throw CocoaError(.featureUnsupported) }
        try await reader.requestAccess()
        try await take(.health(reader)) {}
    }

    func startDemo() async { try? await alone { [self] in if session == nil { openDemo() } } }

    private func openDemo() {
        guard let session = try? Session() else { return phase = .needsKey }
        open(session)
    }

    /// Opens a source that has answered, in the place of the one before it if there is one.
    private func take(_ access: Session.Access, keepingKey: @escaping @MainActor () throws -> Void) async throws {
        try await alone { [self] in
            let accounts = outside.accounts
            let account = accounts?.makeAccount(access.source)
            let new: Session
            do {
                accounts?.hasLeftovers = true
                if let accounts, let account {
                    new = try Session(access, of: account, in: accounts)
                } else {
                    new = try Session(demo: access)
                }
                try keepingKey()
            } catch {
                // The session before it goes on as if nothing had happened.
                if let accounts { try? cleanUp(accounts) }
                throw error
            }
            await close()
            do { try accounts?.remember(account) } catch {
                phase = .failed
                throw error
            }
            open(new)
            if let accounts { try? cleanUp(accounts) } else { try? deleteKeys(but: access.source) }
        }
    }

    /// Forgets the key and deletes everything that came from the source.
    func disconnect() async throws {
        try await alone { [self] in
            guard session != nil else { return }
            let isForgotten = !isDemo || outside.launch.usesDemoServer
            let accounts = isDemo ? nil : outside.accounts
            accounts?.hasLeftovers = true
            await close()
            phase = .needsKey
            try accounts?.remember(nil)
            if let accounts { try cleanUp(accounts) } else if isForgotten { try deleteKeys(but: nil) }
        }
    }

    // MARK: - Steps

    private func open(_ session: Session) {
        self.session = session
        hooks.opened(session)
    }

    private func close() async {
        phase = .switching
        guard let former = session else { return }
        session = nil
        await hooks.stop()
        await hooks.closed(former)
        // Emptied as well as deleted below, in case something still has the file open.
        try? await former.erase()
        try? former.store.close()
    }

    /// Deletes the activities and the keys of every account but the one that is written down.
    private func cleanUp(_ accounts: AccountFolders) throws {
        let current: Account? =
            switch accounts.known {
            case .account(let account): account
            case .nobody: nil
            case .unrecorded(let source): Account(source: source ?? .garmin, folder: nil)
            }
        try accounts.deleteAll(but: current)
        try deleteKeys(but: current?.source)
        accounts.hasLeftovers = false
    }

    private func deleteKeys(but source: Source?) throws {
        if source != .garmin { try outside.garminKeys.delete() }
        if source != .polar { try outside.polarKeys.delete() }
    }

    /// One change at a time. A change that began is carried through, even when the screen that asked for it is gone.
    private func alone(_ work: @escaping @MainActor () async throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            changes.add {
                do {
                    try await work()
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
}
