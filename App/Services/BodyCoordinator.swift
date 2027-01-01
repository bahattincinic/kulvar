import Foundation
import KulvarHealth
import KulvarModel
import KulvarStats
import Observation

/// Turns recovery and weight on and off, and reads them from where they are measured.
@MainActor @Observable
final class BodyCoordinator {
    private let sessions: SessionStore
    private let personal: PersonalDataStore
    private let line = WorkLine()
    private var body: BodyStore { personal.body }

    init(sessions: SessionStore, personal: PersonalDataStore) {
        self.sessions = sessions
        self.personal = personal
    }

    func cancel() { line.cancel() }
    func finish() async { await line.finish() }
    func stop() async { await line.stop() }

    func close() {
        body.show(days: [], source: [], health: [])
        body.problem = nil
    }

    /// Puts recovery on the overview and among the reports, or takes it from there with all that was read.
    func setRecovery(_ isOn: Bool) {
        body.setRecovery(isOn)
        personal.hideUnusedCards()
        if isOn { personal.overview.add(.recovery) } else { personal.overview.remove(.recovery) }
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
        var problem: BodyStore.Problem?
        func attempt(_ read: () async throws -> Void) async {
            do { try await read() } catch is HealthLocked {
                // Worth another try once the iPhone is opened.
            } catch where SyncFailure.isCancellation(error) {
            } catch {
                let failure = SyncFailure(error)
                problem = session.source == .polar && failure == .invalidKey ? .needsPermission : .failed(failure)
            }
        }
        body.isReading = body.showsRecovery || body.showsWeight
        defer { body.isReading = false }
        if body.showsRecovery {
            await attempt { try await session.engine.syncDays(now: .now) }
        } else {
            try? await store.deleteDays()
        }
        if body.showsWeight {
            await attempt { try await session.engine.syncWeights(now: .now) }
        } else {
            try? await store.deleteWeights(of: .source)
        }
        #if os(iOS)
            if body.showsWeight, body.usesAppleHealth {
                await attempt {
                    let first = Calendar.training.startOfDay(for: Calendar.trainingNow()).addingTimeInterval(-2 * 365 * 86_400)
                    try await store.replaceWeights(from: first, of: .appleHealth, with: try await HealthScale().weights(since: first))
                }
            } else {
                try? await store.deleteWeights(of: .appleHealth)
            }
        #endif
        guard !Task.isCancelled else { return }
        body.problem = problem
        await showBody(session)
        body.onChange()
    }

    private func showBody(_ session: Session) async {
        let days = body.showsRecovery ? try? await session.store.days() : nil
        let source = body.showsWeight ? try? await session.store.weights(from: .source) : nil
        let health = body.showsWeight ? try? await session.store.weights(from: .appleHealth) : nil
        guard !Task.isCancelled else { return }
        body.show(days: days ?? [], source: source ?? [], health: health ?? [])
    }
}
