import Foundation
import KulvarGarmin
import KulvarPolar

/// Why a sync or a connection attempt stopped, in terms a person can act on.
enum SyncFailure: Error, Equatable {
    case invalidKey, rateLimited, offline, other

    init(_ error: any Error) {
        self =
            switch error {
            case let failure as SyncFailure: failure
            case GarminError.invalidKey, PolarError.refused: .invalidKey
            case GarminError.rateLimited, PolarError.rateLimited: .rateLimited
            case is URLError: .offline
            default: .other
            }
    }

    static func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    func message(for source: Source) -> LocalizedStringResource {
        switch self {
        case .invalidKey where source == .polar:
            "Polar did not accept the client ID and secret, or access was withdrawn. Disconnect and connect again."
        case .rateLimited where source == .polar:
            "Polar asked for a break. Try again in a while; Kulvar continues where it stopped."
        case .offline where source == .polar: "Polar could not be reached. Check your connection and sync again."
        case .invalidKey where source == .health, .rateLimited where source == .health, .offline where source == .health:
            "Apple Health could not be read. Try again in a while."
        case .invalidKey: "Garmin did not accept the key. It may have expired; create a new one and reconnect."
        case .rateLimited: "Garmin asked for a break. Try again in a while; Kulvar continues where it stopped."
        case .offline: "Garmin could not be reached. Check your connection and sync again."
        case .other: "Something went wrong during the sync. What was already synced is safe."
        }
    }
}
