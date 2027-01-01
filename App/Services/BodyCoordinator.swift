import Foundation
import KulvarDemo
import KulvarHealth
import KulvarModel
import KulvarStats
import KulvarSync
import Observation

/// Turns recovery and weight on and off, and reads them from where they are measured.
@MainActor @Observable
final class BodyCoordinator {
    private let sessions: SessionStore
    private let personal: PersonalDataStore
    private let line = WorkLine()
    private var body: BodyStore { personal.body }
    private let health: (@Sendable () -> any HealthReader)?

    /// - Parameter health: Nil where there is no Apple Health for apps to read.
    init(sessions: SessionStore, personal: PersonalDataStore, health: (@Sendable () -> any HealthReader)?) {
        self.health = health
        self.sessions = sessions
        self.personal = personal
    }

    func cancel() { line.cancel() }
    func finish() async { await line.finish() }
    func stop() async { await line.stop() }

    func close() {
        body.show(days: [], source: [], health: [])
        body.problems = []
    }

    /// Puts recovery on the overview and among the reports, or takes it from there with all that was read.
    func setRecovery(_ isOn: Bool) {
        body.setRecovery(isOn)
        personal.hideUnusedCards()
        if isOn { personal.overview.add(.recovery) } else { personal.overview.remove(.recovery) }
        refresh()
    }

    /// Whether single measures can come from Apple Health: only where there is one, and where not everything does.
    var canChooseHealth: Bool { health != nil && sessions.source != .health }

    /// The same for a source that is only about to be connected.
    func measuresFromHealth(beside source: Source) -> Set<RecoveryMeasure> {
        health != nil && source != .health ? body.measuresFromHealth : []
    }

    /// What is taken from Apple Health now. A choice waits while the training comes from there too, or on a Mac.
    var measuresFromHealth: Set<RecoveryMeasure> { measuresFromHealth(beside: sessions.source) }

    /// What is left for the training source to tell.
    var measuresFromSource: Set<RecoveryMeasure> { sessions.source.measures.subtracting(measuresFromHealth) }

    func take(_ measure: RecoveryMeasure, fromHealth: Bool) {
        body.take(measure, fromHealth: fromHealth)
        refresh()
    }

    /// Weights entered by hand stay, in case this was a mistake.
    func setWeight(_ isOn: Bool) {
        body.setWeight(isOn)
        personal.hideUnusedCards()
        refresh()
    }

    func saveWeight(_ weight: BodyWeight, replacing former: Date? = nil) {
        if let former, former != weight.day { removeWeight(former) }
        body.save([weight])
        if !body.showsWeight { setWeight(true) }
        #if os(iOS)
            if body.usesAppleHealth { Task { try? await HealthScale().save(weight) } }
        #endif
    }

    func removeWeight(_ day: Date) {
        body.remove(day)
        #if os(iOS)
            if body.usesAppleHealth { Task { try? await HealthScale().delete(day) } }
        #endif
    }

    func saveWeightGoal(_ goal: WeightGoal) {
        body.setGoal(goal)
        // The weight they set out from is the first of the line.
        if body.trend.weights.isEmpty { body.save([BodyWeight(day: goal.startDay, kilograms: goal.start)]) }
        if !body.showsWeight { setWeight(true) }
    }

    #if os(iOS)
        func setWeightInAppleHealth(_ isOn: Bool) async {
            if isOn { try? await HealthScale().requestAccess() }
            body.setAppleHealth(isOn)
            refresh()
        }
    #endif

    /// Reads what is turned on and deletes what is not, one time after the other.
    func refresh() { line.add { [weak self] in await self?.read() } }

    private func read() async {
        guard let session = sessions.session, !Task.isCancelled else { return }
        let store = session.store
        // What is known already shows at once.
        await showBody(session)
        var problems: [BodyStore.Problem] = []
        func attempt(_ place: Source, _ read: () async throws -> Void) async {
            do { try await read() } catch is HealthLocked {
                // Worth another try once the iPhone is opened.
            } catch  where SyncFailure.isCancellation(error) {
            } catch {
                let failure = SyncFailure(error)
                let problem = place == .polar && failure == .invalidKey ? BodyStore.Problem.needsPermission : .failed(failure, at: place)
                if !problems.contains(problem) { problems.append(problem) }
            }
        }
        body.isReading = body.showsRecovery || body.showsWeight
        defer { body.isReading = false }
        let (fromHealth, fromSource) = body.showsRecovery ? (measuresFromHealth, measuresFromSource) : ([], [])
        if fromSource.isEmpty {
            try? await store.deleteDays(of: .source)
        } else {
            await attempt(session.source) { try await session.engine.syncDays(now: .now) }
        }
        if fromHealth.isEmpty {
            try? await store.deleteDays(of: .appleHealth)
        } else if let health {
            await attempt(.health) { try await HealthDays(reader: session.isDemo ? DemoHealth() : health(), store: store).sync(fromHealth, now: .now) }
        }
        if body.showsWeight {
            await attempt(session.source) { try await session.engine.syncWeights(now: .now) }
        } else {
            try? await store.deleteWeights(of: .source)
        }
        #if os(iOS)
            if body.showsWeight, body.usesAppleHealth {
                await attempt(.health) {
                    let first = Calendar.training.startOfDay(for: Calendar.trainingNow()).addingTimeInterval(-2 * 365 * 86_400)
                    try await store.replaceWeights(from: first, of: .appleHealth, with: try await HealthScale().weights(since: first))
                }
            } else {
                try? await store.deleteWeights(of: .appleHealth)
            }
        #endif
        guard !Task.isCancelled else { return }
        body.problems = problems
        await showBody(session)
        body.onChange()
    }

    private func showBody(_ session: Session) async {
        var days: [DailyHealth] = []
        if body.showsRecovery {
            let (source, health) = (try? await session.store.days(from: .source), try? await session.store.days(from: .appleHealth))
            days = DailyHealth.combined(source ?? [], health ?? [], taking: measuresFromHealth)
        }
        let source = body.showsWeight ? try? await session.store.weights(from: .source) : nil
        let health = body.showsWeight ? try? await session.store.weights(from: .appleHealth) : nil
        guard !Task.isCancelled else { return }
        body.show(days: days, source: source ?? [], health: health ?? [])
    }
}
