import Foundation
import KulvarHealth
import KulvarModel
import KulvarPolar
import KulvarStats
import Observation

/// Recovery and weight. Both are off until the person turns them on, and nothing about them is read before that.
///
/// What was entered by hand is in a file beside the database, which iPhones leave out of their iCloud backups. It is
/// not synced through iCloud either: Apple allows no health data there.
@MainActor @Observable
final class BodyStore {
    fileprivate struct Contents: Codable {
        var weights: [BodyWeight] = []
        var goal: WeightGoal?
    }

    enum Problem: Equatable {
        /// Polar was connected before this was turned on, and has to be asked again.
        case needsPermission
        case failed(SyncFailure)
    }

    private(set) var showsRecovery = false
    private(set) var showsWeight = false
    /// Whether weights are read from Apple Health and added there, whichever the training source is.
    private(set) var usesAppleHealth = false

    /// Oldest first.
    private(set) var days: [DailyHealth] = []
    private(set) var trend = WeightTrend()
    private var contents = Contents()
    private var sourceWeights: [BodyWeight] = []
    private var healthWeights: [BodyWeight] = []
    var isReading = false
    var problem: Problem?
    private var isDemo = false
    private static let file = SavedFile(name: "Weight.json")
    /// Called when something was entered or read, for the watch.
    @ObservationIgnored var onChange: () -> Void = {}

    var goal: WeightGoal? { contents.goal }
    var ownWeights: [BodyWeight] { contents.weights }

    private enum Key {
        static let recovery = "showsRecovery"
        static let weight = "showsWeight"
        static let appleHealth = "weightInAppleHealth"
    }

    /// - Parameter isOn: Whether the demo starts with both turned on.
    func load(demo: Bool, isOn: Bool) {
        isDemo = demo
        let settings = UserDefaults.standard
        showsRecovery = demo ? isOn : settings.bool(forKey: Key.recovery)
        showsWeight = demo ? isOn : settings.bool(forKey: Key.weight)
        usesAppleHealth = demo ? false : settings.bool(forKey: Key.appleHealth)
        var isBroken = false
        contents = demo ? (isOn ? .demo : Contents()) : Self.file.read(Contents.self, isBroken: &isBroken) ?? Contents()
        show(days: [], source: [], health: [])
    }

    func show(days: [DailyHealth], source: [BodyWeight], health: [BodyWeight]) {
        self.days = days
        (sourceWeights, healthWeights) = (source, health)
        updateTrend()
    }

    /// What the person typed in is what they mean. Garmin Connect also writes to Apple Health, so that comes last.
    private func updateTrend() { trend = WeightTrend(contents.weights, sourceWeights, healthWeights) }

    func setRecovery(_ isOn: Bool) {
        showsRecovery = isOn
        if !isDemo { UserDefaults.standard.set(isOn, forKey: Key.recovery) }
    }

    func setWeight(_ isOn: Bool) {
        showsWeight = isOn
        if !isDemo { UserDefaults.standard.set(isOn, forKey: Key.weight) }
    }

    func setAppleHealth(_ isOn: Bool) {
        usesAppleHealth = isOn
        if !isDemo { UserDefaults.standard.set(isOn, forKey: Key.appleHealth) }
    }

    func save(_ weights: [BodyWeight]) {
        let days = Set(weights.map(\.day))
        contents.weights = (contents.weights.filter { !days.contains($0.day) } + weights).sorted { $0.day < $1.day }
        store()
    }

    func remove(_ day: Date) {
        contents.weights.removeAll { $0.day == day }
        store()
    }

    func setGoal(_ goal: WeightGoal?) {
        contents.goal = goal
        store()
    }

    private func store() {
        updateTrend()
        if !isDemo { _ = Self.file.write(contents) }
        onChange()
    }
}

extension BodyStore.Contents {
    fileprivate static var demo: Self {
        let today = Calendar.training.startOfDay(for: Calendar.trainingNow())
        return Self(
            goal: WeightGoal(
                start: 77.6, startDay: today.addingTimeInterval(-112 * 86_400), target: 73, by: today.addingTimeInterval(63 * 86_400)))
    }
}

extension AppModel {
    /// What Polar has to be asked for besides the training.
    var polarExtras: PolarSignIn.Extras {
        var extras: PolarSignIn.Extras = []
        if body.showsRecovery { extras.insert(.days) }
        if body.showsWeight { extras.insert(.weight) }
        return extras
    }

    /// Puts recovery on the overview and among the reports, or takes it from there with all that was read.
    func setRecovery(_ isOn: Bool) {
        body.setRecovery(isOn)
        hideUnusedCards()
        if isOn { overview.add(.recovery) } else { overview.remove(.recovery) }
        refreshBody()
    }

    /// The overview offers no card for what is turned off.
    func hideUnusedCards() {
        overview.hidden = []
        if !body.showsRecovery { overview.hidden.insert(.recovery) }
        if !body.showsWeight { overview.hidden.insert(.weight) }
    }

    /// Weights entered by hand stay, in case this was a mistake.
    func setWeight(_ isOn: Bool) {
        body.setWeight(isOn)
        hideUnusedCards()
        refreshBody()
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
            refreshBody()
        }
    #endif

    /// Reads what is turned on and deletes what is not, one time after the other.
    func refreshBody() {
        let former = bodyTask
        bodyTask = Task {
            await former?.value
            await readBody()
        }
    }

    func readBody() async {
        guard let session, !Task.isCancelled else { return }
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
        body.isReading = false
        guard !Task.isCancelled else { return }
        body.problem = problem
        await showBody(session)
        body.onChange()
    }

    private func showBody(_ session: Session) async {
        let days = body.showsRecovery ? try? await session.store.days() : nil
        let source = body.showsWeight ? try? await session.store.weights(from: .source) : nil
        let health = body.showsWeight ? try? await session.store.weights(from: .appleHealth) : nil
        body.show(days: days ?? [], source: source ?? [], health: health ?? [])
    }
}
