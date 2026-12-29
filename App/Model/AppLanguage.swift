import Foundation

/// The language chosen inside the app. It uses the system's own per-app setting, which is read at launch,
/// so a change shows after reopening.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, turkish = "tr", english = "en"

    private static let key = "AppleLanguages"

    var id: String { rawValue }

    static var chosen: AppLanguage {
        // Only the app's own domain: the plain lookup would also return the system's languages.
        let domain = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain)
        guard let first = (domain?[key] as? [String])?.first else { return .system }
        return allCases.first { $0 != .system && first.hasPrefix($0.rawValue) } ?? .system
    }

    func choose() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: Self.key)
        } else {
            UserDefaults.standard.set([rawValue], forKey: Self.key)
        }
    }
}
