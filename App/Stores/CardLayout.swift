import Foundation
import Observation

/// A card on a screen whose cards the person chooses and orders.
protocol ScreenCard: RawRepresentable<String>, CaseIterable, Identifiable, Hashable, Sendable {
    /// What the screen shows until the person changes it.
    static var standard: [Self] { get }
    static var storageKey: String { get }
    var width: CardWidth { get }
    var title: LocalizedStringResource { get }
    var symbol: String { get }
}

extension ScreenCard {
    var id: String { rawValue }
}

/// A narrow and a medium card share a row when they come one after the other, and so do two halves.
enum CardWidth {
    case narrow, medium, half, full

    func fits(beside other: CardWidth) -> Bool {
        switch (self, other) {
        case (.narrow, .medium), (.medium, .narrow), (.half, .half): true
        default: false
        }
    }
}

/// Everything the overview can show.
enum OverviewCard: String, ScreenCard {
    case week, sports, daily, year, goals, races, form, recentWeeks, calendar, volume, latest, records, progress, recovery, weight, intensity, play, rhythm

    static let standard: [OverviewCard] = [.week, .sports, .daily, .year]
    static let storageKey = "overviewCards"

    var width: CardWidth {
        switch self {
        case .sports, .year, .form: .narrow
        case .week, .daily, .latest, .records, .progress, .recovery, .weight, .intensity, .play, .rhythm: .medium
        case .goals, .races, .recentWeeks, .calendar, .volume: .full
        }
    }
}

/// Everything the plan can show.
enum PlanCard: String, ScreenCard {
    case workouts, races, goals, gear

    static let standard = allCases
    static let storageKey = "planCards"

    var width: CardWidth { self == .workouts ? .full : .half }
}

/// Which cards a screen shows, and in what order. The demo forgets changes.
@MainActor @Observable
final class CardLayout<Card: ScreenCard> {
    /// Cards of something that is turned off. They are neither shown nor offered.
    var hidden: Set<Card> = []
    private var chosen = Card.standard
    private var isDemo = false
    private let settings: UserDefaults

    init(_ place: PersonalPlace) { settings = place.settings }

    var cards: [Card] { chosen.filter { !hidden.contains($0) } }
    var available: [Card] { Card.allCases.filter { !cards.contains($0) && !hidden.contains($0) } }
    var isStandard: Bool { cards == Card.standard }

    /// Cards from top to bottom, two to a row where they fit.
    func rows(paired: Bool) -> [[Card]] {
        guard paired else { return cards.map { [$0] } }
        var rows: [[Card]] = []
        for card in cards {
            if let last = rows.last, last.count == 1, last[0].width.fits(beside: card.width) {
                rows[rows.count - 1].append(card)
            } else {
                rows.append([card])
            }
        }
        return rows
    }

    func load(demo: Bool) {
        isDemo = demo
        let saved = demo ? nil : settings.stringArray(forKey: Card.storageKey)
        chosen = saved?.compactMap(Card.init) ?? Card.standard
    }

    func add(_ card: Card) {
        guard !chosen.contains(card) else { return }
        chosen.append(card)
        store()
    }

    func remove(_ card: Card) {
        chosen.removeAll { $0 == card }
        store()
    }

    func move(from offsets: IndexSet, to offset: Int) {
        let moved = offsets.map { cards[$0] }
        let before = cards[..<offset].filter { !moved.contains($0) }
        let after = cards[offset...].filter { !moved.contains($0) }
        chosen = before + moved + after
        store()
    }

    /// One place up (-1) or down (1).
    func move(_ card: Card, by step: Int) {
        guard let index = cards.firstIndex(of: card), cards.indices.contains(index + step) else { return }
        var cards = cards
        cards.swapAt(index, index + step)
        chosen = cards
        store()
    }

    /// The order as it was saved elsewhere. Cards this version does not know are left out.
    func restore(_ names: [String]) {
        chosen = names.compactMap(Card.init)
        store()
    }

    func reset() {
        chosen = Card.standard
        if !isDemo { settings.removeObject(forKey: Card.storageKey) }
    }

    private func store() {
        guard !isDemo else { return }
        settings.set(chosen.map(\.rawValue), forKey: Card.storageKey)
    }
}
