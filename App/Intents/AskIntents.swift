import AppIntents
import KulvarModel
import KulvarStats

/// How much was trained in a week, a month or a year, against the one before.
struct TrainingSummaryIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Training Summary"
    static let description = IntentDescription("Says how much you trained and how that compares with the period before.")
    static var parameterSummary: some ParameterSummary { Summary("Get training of \(\.$period)") { \.$sport } }

    @Parameter(title: "Period", default: .thisWeek) var period: PeriodChoice
    @Parameter(title: "Sport") var sport: SportChoice?
    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some ReturnsValue<String> & ProvidesDialog {
        try await app.opened()
        let answer = Answers.summary(app.training.activities, of: period, sport: sport?.sport, now: Calendar.trainingNow())
        return .result(value: answer, dialog: "\(answer)")
    }
}

struct LastActivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Last Activity"
    static let description = IntentDescription("Says what your last activity was, of one sport or of all.")
    static var parameterSummary: some ParameterSummary { Summary("Get last activity") { \.$sport } }

    @Parameter(title: "Sport") var sport: SportChoice?
    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some ReturnsValue<ActivityEntity> & ProvidesDialog {
        try await app.opened()
        let found = app.training.activities.filter { sport == nil || $0.sport == sport?.sport }.max { $0.start < $1.start }
        guard let found else { throw IntentFailure.noActivity }
        return .result(value: ActivityEntity(found), dialog: "\(Answers.last(found))")
    }
}

struct NextRaceIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Next Race"
    static let description = IntentDescription("Says how long it is until your next race and what is left to arrange.")

    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some ReturnsValue<RaceEntity?> & ProvidesDialog {
        try await app.opened()
        let now = Calendar.trainingNow()
        guard let race = app.personal.races.all.upcoming(now: now).first else { return .result(value: nil, dialog: "No race ahead.") }
        return .result(value: RaceEntity(race), dialog: "\(Answers.next(race, now: now))")
    }
}

struct GoalsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Goals"
    static let description = IntentDescription("Says how far you are with each goal.")

    @Dependency private var app: AppContainer

    @MainActor func perform() async throws -> some ReturnsValue<String> & ProvidesDialog {
        try await app.opened()
        let goals = app.personal.goals.all
        let answer =
            goals.isEmpty
            ? String(localized: "No goals yet") : Answers.goals(goals, activities: app.training.activities, now: Calendar.trainingNow())
        return .result(value: answer, dialog: "\(answer)")
    }
}
