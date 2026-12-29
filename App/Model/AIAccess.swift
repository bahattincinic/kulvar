#if os(macOS)
    import Foundation
    import KulvarMCP
    import KulvarStats
    import KulvarStorage
    import Observation

    /// Lets assistants such as Claude read the training data. Off until the person turns it on.
    ///
    /// There are two doors with one key. An assistant on this Mac starts Kulvar itself, which works while the app is
    /// closed (see `AssistantProcess`). Anything else can use a local address while the app is open.
    @MainActor @Observable
    final class AIAccess {
        enum Status: Equatable { case off, ready, portTaken }

        nonisolated static let port: UInt16 = 47_831
        nonisolated static let address = "http://127.0.0.1:\(port)/mcp"
        nonisolated private static let isOnKey = "aiAccess"
        nonisolated private static let keyKey = "aiAccessKey"

        private(set) var isOn = AIAccess.isAllowed
        private(set) var key = AIAccess.storedKey ?? ""
        private(set) var status = Status.off

        private var server: LocalServer?
        private let source: @MainActor () -> TrainingSource?

        /// `source` gives the open session's data, or nil when nobody is connected.
        init(source: @escaping @MainActor () -> TrainingSource?) { self.source = source }

        func setOn(_ isOn: Bool) async {
            self.isOn = isOn
            UserDefaults.standard.set(isOn, forKey: Self.isOnKey)
            if isOn {
                if key.isEmpty { renewKey() }
                await start()
            } else {
                await server?.stop()
                server = nil
                status = .off
            }
        }

        /// Every assistant set up with the old key is locked out at once.
        func renewKey() {
            key = Self.makeKey()
            UserDefaults.standard.set(key, forKey: Self.keyKey)
        }

        func start() async {
            guard isOn, server == nil else { return }
            do {
                let source = source
                let new = LocalServer(
                    port: Self.port,
                    server: try await TrainingServer.make(version: Bundle.main.version, language: AppLanguage.view) {
                        guard let source = await source() else { throw Refusal.notConnected }
                        return source
                    }
                ) { AIAccess.isAllowed ? AIAccess.storedKey : nil }
                server = new
                try await new.start()
                status = .ready
            } catch {
                server = nil
                status = .portTaken
            }
        }

        // The key is in the app's own preferences and not in the Keychain. Assistants keep it in plain settings files
        // anyway, and a process they start in the background must never bring up a Keychain question.
        nonisolated static var isAllowed: Bool { UserDefaults.standard.bool(forKey: isOnKey) }
        nonisolated static var storedKey: String? { UserDefaults.standard.string(forKey: keyKey) }

        private static func makeKey() -> String {
            var generator = SystemRandomNumberGenerator()
            return "kulvar_" + (0..<4).map { _ in String(format: "%016llx", generator.next() as UInt64) }.joined()
        }
    }

    extension Bundle {
        var version: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    }

    extension AppLanguage {
        /// The language the app is showing right now.
        static var view: ViewLanguage { Bundle.main.preferredLocalizations.first == "tr" ? .tr : .en }
    }
#endif
