import CoreSpotlight
import CryptoKit
import Foundation
import KulvarModel
import KulvarStats

/// Where activities and races can be found outside the app.
protocol SearchOutput: Sendable {
    func replace(_ activities: [ActivityEntity], _ races: [RaceEntity]) async throws
    func clear() async
}

/// The device's own search. What is in it stays on the device.
struct SystemSearch: SearchOutput {
    func replace(_ activities: [ActivityEntity], _ races: [RaceEntity]) async throws {
        let index = CSSearchableIndex.default()
        try await index.deleteAllSearchableItems()
        try await index.indexAppEntities(races)
        for start in stride(from: 0, to: activities.count, by: 500) {
            try Task.checkCancellation()
            try await index.indexAppEntities(Array(activities[start..<min(start + 500, activities.count)]))
        }
    }

    func clear() async { try? await CSSearchableIndex.default().deleteAllSearchableItems() }
}

/// Keeps the search up to date, and empties it with the account. The demo is never in it.
@MainActor
final class SearchIndex {
    private static let storageKey = "searchIndex"
    /// Nil in tests and the demo.
    private let output: (any SearchOutput)?
    private let settings: UserDefaults
    private let line = WorkLine()

    init(_ output: (any SearchOutput)?, settings: UserDefaults) {
        self.output = output
        self.settings = settings
    }

    /// Writes only when something that is found or shown has changed: this is called at every start.
    func update(_ activities: [Activity], _ races: [Race]) {
        guard let output else { return }
        line.cancel()
        line.add { [settings] in
            let mark = await inBackground { Self.mark(activities, races) }
            guard !Task.isCancelled, settings.string(forKey: Self.storageKey) != mark else { return }
            // Until it is complete, the next start has to do it again.
            settings.removeObject(forKey: Self.storageKey)
            do {
                let (activities, races) = await inBackground { (activities.map(ActivityEntity.init), races.map(RaceEntity.init)) }
                try await output.replace(activities, races)
                settings.set(mark, forKey: Self.storageKey)
            } catch {}
        }
    }

    func clear() async {
        guard let output else { return }
        await line.stop()
        settings.removeObject(forKey: Self.storageKey)
        await output.clear()
    }

    func finish() async { await line.finish() }

    private nonisolated static func mark(_ activities: [Activity], _ races: [Race]) -> String {
        var hash = SHA256()
        func add(_ parts: Any?...) { hash.update(data: Data((parts.map { "\($0 ?? "")" }.joined(separator: "\u{1F}") + "\u{1E}").utf8)) }
        add(Bundle.main.preferredLocalizations.first)
        for activity in activities {
            add(activity.id, activity.name, activity.sport.rawValue, activity.start.timeIntervalSince1970, activity.duration, activity.distance, activity.locationName)
        }
        for race in races { add(race.id, race.title, race.kind.rawValue, race.day.timeIntervalSince1970, race.place) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
