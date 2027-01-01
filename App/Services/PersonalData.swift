import Foundation
import KulvarModel
import KulvarStats
import KulvarWorkouts

/// Everything a person made by hand, as single items under a name. That is what an export carries and what iCloud
/// syncs. Activities are not among them: those come from where they were recorded.
@MainActor
struct PersonalData {
    enum Kind: String, CaseIterable {
        case goal, race, workout, weight, gear, gearDefault, note
        // Only in an export: devices of different sizes want different cards, and threshold values and body weight say
        // something about a person's body, which has no business in iCloud.
        case athlete, overview, plan, bodyWeight, weightGoal

        static let synced: Set<Kind> = [.goal, .race, .workout, .weight, .gear, .gearDefault, .note]

        init?(key: String) { self.init(rawValue: String(key.prefix { $0 != "/" })) }
        func key(_ id: some CustomStringConvertible) -> String { "\(rawValue)/\(id)" }
    }

    let model: AppModel

    // MARK: - Reading

    /// - Parameter known: Items as they are elsewhere. Notes and the recordings of races are found there by
    ///   the start of the activity, which has another number on a device with another source.
    func items(_ kinds: Set<Kind> = Kind.synced, known: [String: String] = [:]) -> [String: String] {
        var items: [String: String] = [:]
        func add(_ kind: Kind, _ id: some CustomStringConvertible, _ value: some Encodable) {
            if kinds.contains(kind) { items[kind.key(id)] = Self.encode(value) }
        }
        for goal in model.goals.all { add(.goal, goal.id, goal) }
        for race in model.races.all {
            let elsewhere = known[Kind.race.key(race.id)].flatMap { Self.decode(Race.self, $0) }
            add(.race, race.id, elsewhere.map(race.numbered) ?? race)
        }
        for workout in model.workouts.all { add(.workout, workout.id, workout) }
        for (exercise, used) in model.workouts.allUsed { add(.weight, exercise, used) }
        let journal = model.journal.journal
        for gear in journal.gear { add(.gear, gear.id, gear) }
        for item in journal.defaults { add(.gearDefault, "\(item.sport.rawValue)/\(Int(item.from.timeIntervalSince1970))", item) }
        if kinds.contains(.note) {
            let elsewhere = known.filter { Kind(key: $0.key) == .note }.compactMapValues { Self.decode(Journal.Entry.self, $0) }
            for entry in journal.allEntries {
                let key = Kind.note.key(entry.activity)
                let match = elsewhere[key] == nil ? elsewhere.first { $0.value.isNear(entry.start) } : nil
                guard let match, items[match.key] == nil else {
                    items[key] = Self.encode(entry)
                    continue
                }
                var entry = entry
                (entry.activity, entry.start) = (match.value.activity, match.value.start)
                items[match.key] = Self.encode(entry)
            }
        }
        for weight in model.body.ownWeights { add(.bodyWeight, Calendar.trainingDay(weight.day), weight) }
        if let goal = model.body.goal { add(.weightGoal, "", goal) }
        add(.athlete, "", model.workouts.athlete)
        add(.overview, "", model.overview.cards.map(\.rawValue))
        add(.plan, "", model.plan.cards.map(\.rawValue))
        return items
    }

    /// What this version would write for an item, or nil when it cannot read it.
    nonisolated static func normalized(_ key: String, _ value: String) -> String? {
        func pass<Value: Codable>(_ type: Value.Type) -> String? { decode(type, value).flatMap { encode($0) } }
        return switch Kind(key: key) {
        case .goal: pass(Goal.self)
        case .race: pass(Race.self)
        case .workout: pass(Workout.self)
        case .weight: pass(WorkoutStore.Used.self)
        case .gear: pass(Gear.self)
        case .gearDefault: pass(GearDefault.self)
        case .note: pass(Journal.Entry.self)
        case .athlete: pass(Athlete.self)
        case .bodyWeight: pass(BodyWeight.self)
        case .weightGoal: pass(WeightGoal.self)
        case .overview, .plan: pass([String].self)
        case nil: nil
        }
    }

    /// Whether everything of a kind could be read when the app opened.
    func isIntact(_ key: String) -> Bool {
        switch Kind(key: key) {
        case .goal: !model.goals.wasBroken
        case .race: !model.races.wasBroken
        case .workout, .weight, .athlete: !model.workouts.wasBroken
        case .gear, .gearDefault, .note: !model.journal.wasBroken
        case .overview, .plan, .bodyWeight, .weightGoal, nil: true
        }
    }

    func markIntact() {
        model.goals.wasBroken = false
        model.races.wasBroken = false
        model.workouts.wasBroken = false
        model.journal.wasBroken = false
    }

    // MARK: - Writing

    /// Makes this device's items those given. With `deletesOthers` what is not among them is deleted.
    func apply(_ wanted: [String: String], deletesOthers: Bool = false) {
        let current = items(Set(Kind.allCases), known: wanted)
        var savedItems: [Kind: [(key: String, value: String)]] = [:]
        for (key, value) in wanted {
            guard let kind = Kind(key: key), let value = Self.normalized(key, value), value != current[key] else { continue }
            savedItems[kind, default: []].append((key, value))
        }
        var removedItems: [Kind: [(key: String, value: String)]] = [:]
        if deletesOthers {
            for (key, value) in current where wanted[key] == nil {
                if let kind = Kind(key: key), Kind.synced.contains(kind) { removedItems[kind, default: []].append((key, value)) }
            }
        }
        func saved<Value: Decodable>(_ kind: Kind, _ type: Value.Type) -> [Value] {
            (savedItems[kind] ?? []).sorted { $0.key < $1.key }.compactMap { Self.decode(type, $0.value) }
        }
        func removed<Value: Decodable>(_ kind: Kind, _ type: Value.Type) -> [Value] {
            (removedItems[kind] ?? []).compactMap { Self.decode(type, $0.value) }
        }
        func isTouched(_ kinds: Kind...) -> Bool { kinds.contains { savedItems[$0] != nil || removedItems[$0] != nil } }

        if isTouched(.goal) {
            model.goals.update(saving: saved(.goal, Goal.self), removing: Set(removed(.goal, Goal.self).map(\.id)))
        }
        if isTouched(.race) {
            model.races.update(saving: saved(.race, Race.self), removing: Set(removed(.race, Race.self).map(\.id)))
        }
        if isTouched(.workout, .weight) {
            func exercise(_ key: String) -> String { String(key.dropFirst(Kind.weight.rawValue.count + 1)) }
            let used = (savedItems[.weight] ?? []).compactMap { item in
                Self.decode(WorkoutStore.Used.self, item.value).map { (exercise(item.key), $0) }
            }
            model.workouts.update(
                saving: saved(.workout, Workout.self), removing: Set(removed(.workout, Workout.self).map(\.id)),
                used: Dictionary(used) { $1 }, forgetting: Set((removedItems[.weight] ?? []).map { exercise($0.key) }))
        }
        if isTouched(.gear, .gearDefault, .note) {
            let activities = model.activities
            model.journal.change { journal in
                for gear in removed(.gear, Gear.self) { journal.remove(gear.id) }
                for item in removed(.gearDefault, GearDefault.self) { journal.removeDefault(item.sport, from: item.from) }
                for gear in saved(.gear, Gear.self) { journal.save(gear) }
                for item in saved(.gearDefault, GearDefault.self) { journal.restore(item) }
                for entry in removed(.note, Journal.Entry.self) {
                    guard var local = journal.entry(activity: entry.activity, start: entry.start) else { continue }
                    (local.note, local.gear, local.isRace) = ("", .automatic, nil)
                    journal.save(local)
                }
                for var entry in saved(.note, Journal.Entry.self) {
                    if let local = journal.entry(activity: entry.activity, start: entry.start) {
                        (entry.activity, entry.start) = (local.activity, local.start)
                    }
                    journal.save(entry)
                }
                _ = journal.follow(activities)
            }
        }
        if let athlete = saved(.athlete, Athlete.self).first { model.workouts.athlete = athlete }
        let weights = saved(.bodyWeight, BodyWeight.self)
        if !weights.isEmpty { model.body.save(weights) }
        if let goal = saved(.weightGoal, WeightGoal.self).first { model.saveWeightGoal(goal) }
        if !weights.isEmpty, !model.body.showsWeight { model.setWeight(true) }
        if let cards = saved(.overview, [String].self).first { model.overview.restore(cards) }
        if let cards = saved(.plan, [String].self).first { model.plan.restore(cards) }
    }

    /// Goals and races entered on both devices before they were connected. Those from elsewhere take their place.
    func removeTwins(of elsewhere: [String: String]) {
        let id = UUID()
        func plain(_ goal: Goal) -> Goal {
            var goal = goal
            goal.id = id
            return goal
        }
        func plain(_ race: Race) -> Race {
            var race = race
            race.id = id
            for index in race.tasks.indices { race.tasks[index].id = id }
            return race
        }
        func others<Value: Decodable>(_ kind: Kind, _ type: Value.Type) -> [Value] {
            elsewhere.filter { Kind(key: $0.key) == kind }.compactMap { Self.decode(type, $0.value) }
        }
        let (goals, races) = (others(.goal, Goal.self), others(.race, Race.self))
        let sameGoals = model.goals.all.filter { mine in goals.contains { $0.id != mine.id && plain($0) == plain(mine) } }
        let sameRaces = model.races.all.filter { mine in races.contains { $0.id != mine.id && plain($0) == plain(mine) } }
        if !sameGoals.isEmpty { model.goals.update(saving: [], removing: Set(sameGoals.map(\.id))) }
        if !sameRaces.isEmpty { model.races.update(saving: [], removing: Set(sameRaces.map(\.id))) }
    }

    /// Always the same text for the same item, so that texts can be compared.
    private nonisolated static func encode(_ value: some Encodable) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) }
    }

    private nonisolated static func decode<Value: Decodable>(_ type: Value.Type, _ text: String) -> Value? {
        try? JSONDecoder().decode(type, from: Data(text.utf8))
    }
}
