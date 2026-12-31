import Foundation

/// What a person made by hand, item by item, with when each last changed. Two devices that exchange ledgers end up
/// with the same items: the later change of an item wins, and a deletion is a change too.
///
/// The app keeps its items without such times. A ledger finds out what changed by comparing them with what it knew.
public struct Ledger: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        /// The item as JSON. Nil once it was deleted.
        public var value: String?
        public var changed: Date

        public init(value: String?, changed: Date) {
            self.value = value
            self.changed = changed
        }

        /// Items that changed at the same moment are ordered by what they say, so every device picks the same one.
        fileprivate func isNewer(than other: Item) -> Bool {
            changed == other.changed ? (value ?? "") > (other.value ?? "") : changed > other.changed
        }
    }

    public private(set) var items: [String: Item] = [:]

    public init() {}

    /// Everything that is not deleted.
    public var values: [String: String] { items.compactMapValues(\.value) }

    /// Takes in what is on this device now.
    ///
    /// - Parameters:
    ///   - known: What this version of the app makes of a value. Nil for one it cannot read, which a newer version wrote
    ///     and which is left alone.
    ///   - mayBeDeleted: Whether an item that is not there was deleted, and not just lost with a broken file.
    public mutating func record(
        _ current: [String: String], now: Date, known: (String, String) -> String?, mayBeDeleted: (String) -> Bool = { _ in true }
    ) {
        for (key, value) in current {
            if let old = items[key]?.value, old == value || known(key, old) == value { continue }
            set(value, for: key, now: now)
        }
        for (key, old) in values where current[key] == nil && known(key, old) != nil && mayBeDeleted(key) {
            set(nil, for: key, now: now)
        }
    }

    private mutating func set(_ value: String?, for key: String, now: Date) {
        // After what it replaces, even when this device's clock is behind.
        let changed = items[key].map { max(now, $0.changed.addingTimeInterval(0.001)) } ?? now
        items[key] = Item(value: value, changed: changed)
    }

    public mutating func merge(_ other: Ledger) {
        for (key, item) in other.items where items[key].map(item.isNewer) ?? true { items[key] = item }
    }
}
