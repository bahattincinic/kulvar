import Foundation
import KulvarStats
import Observation

/// The goals the person set, kept on this device. The demo has its own and forgets them.
@MainActor @Observable
final class Goals {
    private(set) var all: [Goal] = []
    private var isDemo = false
    @ObservationIgnored var onChange: () -> Void = {}

    nonisolated private static let storageKey = "goals"

    nonisolated static let demo = [
        Goal(granularity: .week, metric: .duration, target: 6 * 3600),
        Goal(granularity: .year, metric: .distance, sport: .run, target: 1_500_000),
    ]

    nonisolated static var saved: [Goal] {
        UserDefaults.standard.data(forKey: storageKey).flatMap { try? JSONDecoder().decode([Goal].self, from: $0) } ?? []
    }

    func load(demo: Bool) {
        isDemo = demo
        all = demo ? Self.demo : Self.saved
    }

    /// Adds a goal, or replaces the one with the same ID.
    func save(_ goal: Goal) {
        if let index = all.firstIndex(where: { $0.id == goal.id }) { all[index] = goal } else { all.append(goal) }
        store()
    }

    func remove(_ goal: Goal) {
        all.removeAll { $0.id == goal.id }
        store()
    }

    private func store() {
        defer { onChange() }
        guard !isDemo else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.storageKey)
    }
}
