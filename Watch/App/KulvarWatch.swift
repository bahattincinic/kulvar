import KulvarStats
import SwiftUI
import WatchConnectivity
import WidgetKit

@main
struct KulvarWatch: App {
    @State private var model = WatchModel()

    var body: some Scene {
        WindowGroup {
            WatchPages(digest: model.digest)
                .task { model.start() }
        }
    }
}

/// The last digest the iPhone sent. It is kept in a file, where the complications find it too.
@MainActor @Observable
final class WatchModel {
    private(set) var digest: TrainingDigest?
    @ObservationIgnored private let receiver = Receiver()
    /// For pictures, and for trying it without an iPhone.
    private static var showsSample: Bool { ProcessInfo.processInfo.arguments.contains("-sample") }

    init() {
        guard !Self.showsSample else {
            digest = .sample
            return
        }
        digest = WidgetFile.read()
        if let language = digest?.language, Bundle.main.preferredLocalizations.first != language {
            UserDefaults.standard.set([language], forKey: "AppleLanguages")
        }
    }

    func start() {
        guard !Self.showsSample else { return }
        receiver.onChange = { [weak self] in Task { @MainActor in self?.digest = WidgetFile.read() } }
        WCSession.default.delegate = receiver
        WCSession.default.activate()
    }
}

private final class Receiver: NSObject, WCSessionDelegate {
    nonisolated(unsafe) var onChange: @Sendable () -> Void = {}

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {
        keep(session.receivedApplicationContext)
    }

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) { keep(context) }

    private func keep(_ context: [String: Any]) {
        // The key is the one the iPhone's WatchLink uses.
        guard let data = context["digest"] as? Data else { return }
        if data.isEmpty {
            WidgetFile.delete()
        } else {
            guard let digest = try? TrainingDigest(packed: data), digest != WidgetFile.read() else { return }
            try? WidgetFile.write(digest)
        }
        WidgetCenter.shared.reloadAllTimelines()
        onChange()
    }
}
