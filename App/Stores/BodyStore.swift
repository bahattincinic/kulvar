import Foundation
import KulvarModel
import KulvarStats
import Observation

/// Recovery and weight. Both are off until the person turns them on, and nothing about them is read before that.
///
/// What was entered by hand is in a file beside the database, which iPhones leave out of their iCloud backups. It is
/// not synced through iCloud either: Apple allows no health data there.
@MainActor @Observable
final class BodyStore {
    struct Contents: Codable {
        var weights: [BodyWeight] = []
        var goal: WeightGoal?
    }

    enum Problem: Hashable {
        /// Polar was connected before this was turned on, and has to be asked again.
        case needsPermission
        case failed(SyncFailure, at: Source)
    }

    private(set) var showsRecovery = false
    private(set) var showsWeight = false
    /// Whether weights are read from Apple Health and added there, whichever the training source is.
    private(set) var usesAppleHealth = false
    /// What is taken from Apple Health although the training comes from elsewhere. It outlives a change of that source.
    private(set) var measuresFromHealth: Set<RecoveryMeasure> = []

    /// Oldest first.
    private(set) var days: [DailyHealth] = []
    private(set) var trend = WeightTrend()
    private var contents = Contents()
    private var sourceWeights: [BodyWeight] = []
    private var healthWeights: [BodyWeight] = []
    var isReading = false
    /// One for each place at most, so that a failure of one does not hide the other's.
    var problems: [Problem] = []
    private var isDemo = false
    /// Set when the file could not be written, until the next time it can.
    private(set) var failedToSave = false
    private let settings: UserDefaults
    @ObservationIgnored private let file: SavedFile<Contents>
    /// Called when something was entered or read, for the watch.
    @ObservationIgnored var onChange: () -> Void = {}

    init(_ place: PersonalPlace) {
        settings = place.settings
        file = SavedFile(name: "Weight.json", in: place.folder)
    }

    var goal: WeightGoal? { contents.goal }
    var ownWeights: [BodyWeight] { contents.weights }

    private enum Key {
        static let recovery = "showsRecovery"
        static let weight = "showsWeight"
        static let appleHealth = "weightInAppleHealth"
        static let measures = "measuresFromAppleHealth"
    }

    /// - Parameter isOn: Whether the demo starts with both turned on.
    func load(demo: Bool, isOn: Bool) {
        isDemo = demo
        showsRecovery = demo ? isOn : settings.bool(forKey: Key.recovery)
        showsWeight = demo ? isOn : settings.bool(forKey: Key.weight)
        usesAppleHealth = demo ? false : settings.bool(forKey: Key.appleHealth)
        measuresFromHealth = demo ? [] : Set((settings.stringArray(forKey: Key.measures) ?? []).compactMap(RecoveryMeasure.init))
        contents = demo ? (isOn ? .demo : Contents()) : file.read() ?? Contents()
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
        if !isDemo { settings.set(isOn, forKey: Key.recovery) }
    }

    func setWeight(_ isOn: Bool) {
        showsWeight = isOn
        if !isDemo { settings.set(isOn, forKey: Key.weight) }
    }

    func setAppleHealth(_ isOn: Bool) {
        usesAppleHealth = isOn
        if !isDemo { settings.set(isOn, forKey: Key.appleHealth) }
    }

    func take(_ measure: RecoveryMeasure, fromHealth: Bool) {
        if fromHealth { measuresFromHealth.insert(measure) } else { measuresFromHealth.remove(measure) }
        if !isDemo { settings.set(measuresFromHealth.map(\.rawValue).sorted(), forKey: Key.measures) }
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
        if !isDemo { failedToSave = !file.write(contents) }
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
