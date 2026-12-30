import Foundation
import Observation

/// Everything the overview can show.
enum OverviewCard: String, CaseIterable, Identifiable, Sendable {
    case week, year, races, goals, recentWeeks, calendar, latest, form, volume, records

    var id: String { rawValue }

    /// Until the person changes it.
    static let standard: [OverviewCard] = [.week, .year, .races, .goals, .recentWeeks, .calendar, .latest]

    /// These fit in the narrow column next to the week.
    var isNarrow: Bool { self == .year || self == .form }
}

/// Which cards the overview shows, and in what order. The demo forgets changes.
@MainActor @Observable
final class OverviewLayout {
    private(set) var cards = OverviewCard.standard
    private var isDemo = false
    private static let storageKey = "overviewCards"

    var available: [OverviewCard] { OverviewCard.allCases.filter { !cards.contains($0) } }

    /// Cards from top to bottom. The week shares its row with a narrow card that stands next to it.
    var rows: [[OverviewCard]] {
        var rows: [[OverviewCard]] = []
        for card in cards {
            if let last = rows.last, last.count == 1, (last[0] == .week && card.isNarrow) || (last[0].isNarrow && card == .week) {
                rows[rows.count - 1].append(card)
            } else {
                rows.append([card])
            }
        }
        return rows
    }

    func load(demo: Bool) {
        isDemo = demo
        let saved = demo ? nil : UserDefaults.standard.stringArray(forKey: Self.storageKey)
        cards = saved?.compactMap(OverviewCard.init) ?? OverviewCard.standard
    }

    func add(_ card: OverviewCard) {
        guard !cards.contains(card) else { return }
        cards.append(card)
        store()
    }

    func remove(_ card: OverviewCard) {
        cards.removeAll { $0 == card }
        store()
    }

    func move(from offsets: IndexSet, to offset: Int) {
        let moved = offsets.map { cards[$0] }
        let before = cards[..<offset].filter { !moved.contains($0) }
        let after = cards[offset...].filter { !moved.contains($0) }
        cards = before + moved + after
        store()
    }

    /// One place up (-1) or down (1).
    func move(_ card: OverviewCard, by step: Int) {
        guard let index = cards.firstIndex(of: card), cards.indices.contains(index + step) else { return }
        cards.swapAt(index, index + step)
        store()
    }

    func reset() {
        cards = OverviewCard.standard
        if !isDemo { UserDefaults.standard.removeObject(forKey: Self.storageKey) }
    }

    private func store() {
        guard !isDemo else { return }
        UserDefaults.standard.set(cards.map(\.rawValue), forKey: Self.storageKey)
    }
}
