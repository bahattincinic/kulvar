#if os(iOS)
    import Foundation
    import KulvarStats
    import WatchConnectivity

    /// Hands the watch the same digest the widgets read. The system delivers the newest one, also when the watch is out of
    /// reach for a while.
    final class WatchLink: NSObject, WCSessionDelegate, Sendable {
        static let shared = WatchLink()
        /// Also in the watch app.
        static let key = "digest"

        /// An iPad has no watch.
        func start() {
            guard WCSession.isSupported() else { return }
            WCSession.default.delegate = self
            WCSession.default.activate()
        }

        /// Sends what is in the widget file, or word that there is nothing any more.
        func update() {
            guard WCSession.isSupported() else { return }
            let session = WCSession.default
            guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
            let packed = WidgetFile.read().flatMap { try? $0.packed() } ?? Data()
            // Only fails for reasons the next sync gets past.
            try? session.updateApplicationContext([Self.key: packed])
        }

        func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {
            update()
        }

        /// The watch app was just installed, or another watch was paired.
        func sessionWatchStateDidChange(_ session: WCSession) { update() }
        func sessionDidBecomeInactive(_ session: WCSession) {}
        func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    }
#endif
