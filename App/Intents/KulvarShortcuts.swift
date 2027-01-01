import AppIntents

/// What works with Siri, in Spotlight and on the Action button without setting anything up. The Turkish phrases are in
/// AppShortcuts.xcstrings, under the first phrase of each.
struct KulvarShortcuts: AppShortcutsProvider {
    static let shortcutTileColor = ShortcutTileColor.orange

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TrainingSummaryIntent(),
            phrases: [
                "How is my training in \(.applicationName)", "How is my week in \(.applicationName)",
                "How much did I train in \(.applicationName)", "My training \(\.$period) in \(.applicationName)",
            ], shortTitle: "Training Summary", systemImageName: "chart.bar")
        AppShortcut(
            intent: LastActivityIntent(),
            phrases: [
                "What was my last activity in \(.applicationName)", "Show my last workout in \(.applicationName)",
                "My last \(\.$sport) in \(.applicationName)",
            ], shortTitle: "Last Activity", systemImageName: "figure.run")
        AppShortcut(
            intent: NextRaceIntent(),
            phrases: [
                "When is my next race in \(.applicationName)", "How long until my race in \(.applicationName)",
            ], shortTitle: "Next Race", systemImageName: "flag.checkered")
        AppShortcut(
            intent: GoalsIntent(),
            phrases: [
                "How are my goals in \(.applicationName)", "Am I on track with my goals in \(.applicationName)",
            ], shortTitle: "Goals", systemImageName: "target")
        AppShortcut(
            intent: AddWeightIntent(),
            phrases: [
                "Add my weight in \(.applicationName)", "Log my weight in \(.applicationName)",
            ], shortTitle: "Add Weight", systemImageName: "scalemass")
        AppShortcut(
            intent: SyncIntent(),
            phrases: [
                "Sync \(.applicationName)", "Get my new activities in \(.applicationName)",
            ], shortTitle: "Sync", systemImageName: "arrow.triangle.2.circlepath")
        AppShortcut(
            intent: OpenScreenIntent(),
            phrases: [
                "Open \(\.$target) in \(.applicationName)", "Show \(\.$target) in \(.applicationName)",
            ], shortTitle: "Open Screen", systemImageName: "square.grid.2x2")
    }
}
