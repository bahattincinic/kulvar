import AppIntents
import Foundation

/// Why Siri or a shortcut got no answer. Said aloud, so each names what to do.
enum IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    case notConnected, notOpened, notSaved, noActivity, noRace, notSynced

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notConnected: "Open Kulvar and connect your training first."
        case .notOpened: "Kulvar could not read your training. Unlock your device, open Kulvar and try again."
        case .notSaved: "This could not be saved. Check the free space on this device."
        case .noActivity: "There is no such activity in Kulvar."
        case .noRace: "There is no such race in Kulvar."
        case .notSynced: "The sync did not work. Open Kulvar to see why."
        }
    }
}

extension AppContainer {
    /// Returns once the training is there. Siri may have started the app without a window, and then nothing else
    /// opens it.
    func opened() async throws {
        #if os(iOS)
            WatchLink.shared.start()
        #endif
        await sessions.start()
        for _ in 0..<200 {
            switch sessions.phase {
            case .ready: return
            case .needsKey: throw IntentFailure.notConnected
            case .failed: throw IntentFailure.notOpened
            case .loading, .switching: try await Task.sleep(for: .milliseconds(50))
            }
        }
        throw IntentFailure.notOpened
    }
}
