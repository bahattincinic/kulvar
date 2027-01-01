import AppIntents
import KulvarModel

// Also what a tap on a result in Spotlight runs.

struct OpenActivityIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Activity"
    static let description = IntentDescription("Opens an activity with its map and charts.")

    @Parameter(title: "Activity") var target: ActivityEntity
    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some IntentResult {
        try await app.opened()
        guard let activity = app.training.activities.first(where: { $0.id == Int64(target.id) }) else { throw IntentFailure.noActivity }
        app.router.showActivity(activity)
        return .result()
    }
}

struct OpenRaceIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Race"
    static let description = IntentDescription("Opens a race of your plan.")

    @Parameter(title: "Race") var target: RaceEntity
    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some IntentResult {
        try await app.opened()
        guard app.personal.races.all.contains(where: { $0.id == target.id }) else { throw IntentFailure.noRace }
        app.router.showRace(target.id)
        return .result()
    }
}

struct OpenScreenIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Screen"
    static let description = IntentDescription("Opens one of Kulvar's screens.")

    @Parameter(title: "Screen") var target: ScreenChoice
    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some IntentResult {
        app.router.screen = target.destination
        return .result()
    }
}
