#if os(macOS)
    import Foundation
    import KulvarFIT
    import KulvarMCP
    import KulvarModel
    import KulvarStats
    import KulvarStorage
    import MCP

    /// Kulvar without a window, started by an assistant with `--mcp` and spoken to over standard input and output.
    /// It only reads what the app has already fetched.
    enum AssistantProcess {
        static let argument = "--mcp"
        static let keyVariable = "KULVAR_KEY"

        static func run() async -> Never {
            do {
                let server = try await TrainingServer.make(
                    version: Bundle.main.version, language: AppLanguage.view, source: makeSource())
                try await server.start(transport: StdioTransport())
                try await server.waitUntilFinished()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("kulvar: \(error)\n".utf8))
                exit(1)
            }
        }

        private static func makeSource() -> @Sendable () async throws -> TrainingSource {
            if LaunchOptions.current.startsInDemo {
                let demo = Task {
                    let session = try Session()
                    try await session.engine.syncActivities(full: false) { _ in }
                    return session.trainingSource(goals: Goal.demo, races: Race.demo)
                }
                return { try await demo.value }
            }
            let key = ProcessInfo.processInfo.environment[keyVariable]
            return {
                guard AIAccess.isAllowed else { throw Refusal.turnedOff }
                guard let key, key == AIAccess.storedKey else { throw Refusal.wrongKey }
                return try Session.savedData(in: .standard)
            }
        }
    }

    extension Session {
        /// The open session. A recording that is not here yet is fetched from its source.
        func trainingSource(goals: [Goal], races: [Race]) -> TrainingSource {
            let engine = engine
            return TrainingSource(store: store, goals: goals, races: races, isDemo: isDemo, name: source.name) {
                try await engine.track(for: $0)
            }
        }

        /// What is on disk, without the key.
        static func savedData(in place: PersonalPlace) throws -> TrainingSource {
            let accounts = AccountFolders(place)
            let account: Account
            switch accounts.known {
            case .account(let known): account = known
            case .unrecorded(let source): account = Account(source: source ?? .garmin, folder: nil)
            case .nobody: throw Refusal.notConnected
            }
            let database = accounts.database(of: account)
            guard FileManager.default.fileExists(atPath: database.path) else { throw Refusal.notConnected }
            let files = FileArchive(readingAt: accounts.files(of: account))
            do {
                return TrainingSource(
                    store: try ActivityStore(readingAt: database), goals: SavedList<Goal>.saved(in: place.settings),
                    races: SavedList<Race>.saved(in: place.settings), isDemo: false, name: account.source.name
                ) {
                    try files.read($0.id).map { try Track(fit: $0) }
                }
            } catch is ActivityStore.OutdatedDatabase {
                throw Refusal.outdated
            }
        }
    }
#endif
