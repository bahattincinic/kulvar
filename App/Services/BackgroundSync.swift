#if os(iOS)
    import BackgroundTasks

    /// Asks iOS to wake Kulvar now and then, so that widgets do not wait for the app to be opened. iOS picks the moment,
    /// more often for apps that are used a lot.
    @MainActor
    enum BackgroundSync {
        /// Also in the Info.plist.
        nonisolated static let identifier = "app.kulvar.sync"

        static func schedule() {
            guard AutoSync.isOn() else { return }
            let request = BGAppRefreshTaskRequest(identifier: identifier)
            request.earliestBeginDate = .now.addingTimeInterval(AutoSync.interval)
            // Fails in the simulator and where background refresh is turned off. The app then syncs when it is opened.
            try? BGTaskScheduler.shared.submit(request)
        }
    }
#endif
