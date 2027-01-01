import AppIntents
import KulvarModel
import KulvarStats

/// Writes down today's weight, as the weight screen does.
struct AddWeightIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Weight"
    static let description = IntentDescription("Adds your weight of today to Kulvar.")
    /// The weight of a person is not for whoever picks up the iPhone.
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$weight) as today's weight") }

    @Parameter(title: "Weight", defaultUnit: .kilograms, requestValueDialog: "How much do you weigh?")
    var weight: Measurement<UnitMass>
    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some ProvidesDialog {
        try await app.opened()
        let kilograms = weight.converted(to: .kilograms).value
        guard BodyWeight.plausible.contains(kilograms) else { throw $weight.needsValueError("That cannot be right. How much do you weigh?") }
        app.body.saveWeight(BodyWeight(day: Calendar.training.startOfDay(for: Calendar.trainingNow()), kilograms: kilograms))
        guard !app.personal.body.failedToSave else { throw IntentFailure.notSaved }
        return .result(dialog: "Saved \(Format.bodyWeight(kilograms)) for today.")
    }
}

struct SyncIntent: AppIntent {
    static let title: LocalizedStringResource = "Sync Training"
    static let description = IntentDescription("Gets new activities from where your training comes from.")

    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some ReturnsValue<Int> & ProvidesDialog {
        try await app.opened()
        let count = try await app.syncList()
        return .result(value: count, dialog: count == 0 ? "No new activities." : "New activities: \(count).")
    }
}

extension AppContainer {
    /// Reads the list of activities and says how many are new. Maps and charts go on by themselves: they can take an
    /// hour, and the system gives a shortcut half a minute.
    func syncList() async throws -> Int {
        guard let store = sessions.session?.store else { throw IntentFailure.notConnected }
        let before = Set(training.activities.map(\.id))
        sync.start()
        for _ in 0..<250 where sync.isReadingList { try await Task.sleep(for: .milliseconds(100)) }
        guard !sync.isReadingList else { throw IntentFailure.notSynced }
        // It may have ended without an error and without an answer, as with Apple Health on a locked iPhone.
        guard let last = sync.lastSync, last > .now.addingTimeInterval(-60) else { throw IntentFailure.notSynced }
        return try await store.activities().count { !before.contains($0.id) }
    }
}
