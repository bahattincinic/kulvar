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
    /// Set when the last change could not be kept, until the next one can.
    private(set) var failedToSave = false
    private var isDemo = false
    private let settings: UserDefaults
    /// Items this version cannot read, as a newer one wrote them. They are kept as they are.
    @ObservationIgnored private var unread: [Any] = []
    /// Whether a list was there and could be read as a whole. Without that an item that is missing was not deleted.
    @ObservationIgnored private var isIntact = false
    @ObservationIgnored var onChange: () -> Void = {}

    init(_ place: PersonalPlace) { settings = place.settings }

    /// What is saved, without a store. One item that cannot be read does not take the others with it.
    nonisolated static func saved(in settings: UserDefaults) -> [Item] { read(settings).items }

    private nonisolated static func read(_ settings: UserDefaults) -> (items: [Item], unread: [Any], isIntact: Bool) {
        guard let data = settings.data(forKey: Item.storageKey) else { return ([], [], false) }
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            // Kept aside, so that the next change does not overwrite it.
            settings.set(data, forKey: Item.storageKey + ".unreadable")
            return ([], [], false)
        }
        var (items, unread): ([Item], [Any]) = ([], [])
        for element in list {
            if let data = try? JSONSerialization.data(withJSONObject: element, options: .fragmentsAllowed),
                let item = try? JSONDecoder().decode(Item.self, from: data)
            {
                items.append(item)
            } else {
                unread.append(element)
            }
        }
        return (items, unread, true)
    }

    func load(demo: Bool) {
        isDemo = demo
        (all, unread, isIntact) = demo ? (Item.demo, [], false) : Self.read(settings)
    }

    private static func id(_ element: Any) -> String? { (element as? [String: Any])?["id"] as? String }

    /// Whether an item that is not among the others was really deleted.
    func mayBeDeleted(_ id: String) -> Bool { isIntact && !unread.contains { Self.id($0) == id } }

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
        do {
            let items = try all.map { try JSONSerialization.jsonObject(with: try JSONEncoder().encode($0)) }
            unread.removeAll { element in all.contains { "\($0.id)" == Self.id(element) } }
            settings.set(try JSONSerialization.data(withJSONObject: items + unread), forKey: Item.storageKey)
            failedToSave = false
            isIntact = true
        } catch { failedToSave = true }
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
