#if os(macOS)
    import Observation
    import Sparkle

    /// Looks for new releases on GitHub. Sparkle only installs one signed with Kulvar's own key.
    @MainActor @Observable
    final class Updater {
        @ObservationIgnored private let controller: SPUStandardUpdaterController

        var checksAutomatically: Bool {
            didSet { controller.updater.automaticallyChecksForUpdates = checksAutomatically }
        }

        init() {
            #if DEBUG
                // A build from Xcode must not replace itself.
                let isRelease = false
            #else
                let isRelease = true
            #endif
            controller = SPUStandardUpdaterController(
                startingUpdater: isRelease, updaterDelegate: nil, userDriverDelegate: nil)
            checksAutomatically = controller.updater.automaticallyChecksForUpdates
        }

        func check() { controller.checkForUpdates(nil) }
    }
#endif
