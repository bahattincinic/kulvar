import Foundation
import KulvarGarmin

/// Why a sync or a connection attempt stopped, in terms a person can act on.
enum SyncFailure: Error, Equatable {
    case invalidKey, rateLimited, offline, other

    init(_ error: any Error) {
        self =
            switch error {
            case let failure as SyncFailure: failure
            case GarminError.invalidKey: .invalidKey
            case GarminError.rateLimited: .rateLimited
            case is URLError: .offline
            default: .other
            }
    }

    static func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    var message: LocalizedStringResource {
        switch self {
        case .invalidKey: "Garmin did not accept the key. It may have expired; create a new one and reconnect."
        case .rateLimited: "Garmin asked for a break. Try again in a while; Kulvar continues where it stopped."
        case .offline: "Garmin could not be reached. Check your connection and sync again."
        case .other: "Something went wrong during the sync. What was already synced is safe."
        }
    }
}
