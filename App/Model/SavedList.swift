import Foundation
import KulvarModel
import KulvarStats
import Observation

/// Something the person enters by hand and Kulvar keeps on this device.
protocol SavedItem: Identifiable, Codable, Sendable {
    static var storageKey: String { get }
    /// What the demo shows instead.
    static var demo: [Self] { get }
}

/// The goals or races the person entered. The demo has its own and forgets changes.
@MainActor @Observable
final class SavedList<Item: SavedItem> {
    private(set) var all: [Item] = []
    private var isDemo = false
    /// What was saved could not be read, so an item that is missing was not deleted.
    @ObservationIgnored var wasBroken = false
    @ObservationIgnored var onChange: () -> Void = {}

    nonisolated static var saved: [Item] {
        UserDefaults.standard.data(forKey: Item.storageKey).flatMap { try? JSONDecoder().decode([Item].self, from: $0) }
            ?? []
    }

    func load(demo: Bool) {
        isDemo = demo
        all = demo ? Item.demo : Self.saved
        wasBroken = !demo && all.isEmpty && (UserDefaults.standard.data(forKey: Item.storageKey)?.count ?? 0) > 2
    }

    /// Takes over many changes at once.
    func update(saving items: [Item], removing ids: Set<Item.ID>) {
        all.removeAll { ids.contains($0.id) }
        for item in items {
            if let index = all.firstIndex(where: { $0.id == item.id }) { all[index] = item } else { all.append(item) }
        }
        store()
    }

    /// Adds an item, or replaces the one with the same ID.
    func save(_ item: Item) {
        if let index = all.firstIndex(where: { $0.id == item.id }) { all[index] = item } else { all.append(item) }
        store()
    }

    func remove(_ item: Item) {
        all.removeAll { $0.id == item.id }
        store()
    }

    private func store() {
        defer { onChange() }
        guard !isDemo else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Item.storageKey)
    }
}

extension Goal: SavedItem {
    static let storageKey = "goals"

    static let demo = [
        Goal(granularity: .week, metric: .duration, target: 6 * 3600),
        Goal(granularity: .year, metric: .distance, sport: .run, target: 1_500_000),
    ]
}

extension Race: SavedItem {
    static let storageKey = "races"

    static var demo: [Race] {
        let now = Calendar.trainingNow()
        func day(_ offset: Int) -> Date { now.addingTimeInterval(Double(offset) * 86_400) }
        let lastSunday = Period(.week, containing: now).start.addingTimeInterval(-86_400)
        return [
            Race(
                title: "Riverside Marathon", on: day(47), kind: .marathon, note: "Flat course, start at 9:00.",
                goals: ["Under 3:30", "Even pace to 30 km"], place: "Riverside",
                tasks: [
                    Task(title: String(localized: "Registration"), isDone: true),
                    Task(title: String(localized: "Place to stay"), isDone: true),
                    Task(title: String(localized: "Travel"), reminder: day(5)),
                    Task(title: String(localized: "Health certificate"), reminder: day(20)),
                    Task(title: String(localized: "Pick up the start number"), reminder: day(46)),
                ]),
            Race(title: "Alpine Gran Fondo", on: day(166), kind: .granFondo, goals: ["Finish strong on the last climb"]),
            Race(title: "City Half Marathon", on: lastSunday, kind: .halfMarathon, goals: ["Under 1:40"]),
        ]
    }
}
