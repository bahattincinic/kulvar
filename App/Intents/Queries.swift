import AppIntents
import KulvarModel
import KulvarStats

/// Finds activities by what was said, and by sport, day, distance or time in a shortcut.
struct ActivityQuery: EntityStringQuery, EntityPropertyQuery {
    /// One line of a shortcut's filter.
    struct Condition: Sendable {
        var holds: @Sendable (Activity) -> Bool
        init(_ holds: @escaping @Sendable (Activity) -> Bool) { self.holds = holds }
    }

    @Dependency private var app: AppContainer

    @MainActor func entities(for identifiers: [Int]) async throws -> [ActivityEntity] {
        try await app.opened()
        let wanted = Set(identifiers.map(Int64.init))
        return app.training.activities.filter { wanted.contains($0.id) }.map(ActivityEntity.init)
    }

    @MainActor func entities(matching string: String) async throws -> [ActivityEntity] {
        try await app.opened()
        let (filter, journal) = (ActivityFilter(search: string), app.personal.journal.journal)
        return app.training.activities.lazy.filter { filter.matches($0, note: journal.note($0)) }.prefix(50).map(ActivityEntity.init)
    }

    @MainActor func suggestedEntities() async throws -> [ActivityEntity] {
        try await app.opened()
        return app.training.activities.prefix(20).map(ActivityEntity.init)
    }

    // Written once and never changed, which AppIntents does not say of its types.
    nonisolated(unsafe) static let properties = QueryProperties {
        Property(\ActivityEntity.$sport) {
            EqualToComparator { choice in Condition { $0.sport == choice.sport } }
            NotEqualToComparator { choice in Condition { $0.sport != choice.sport } }
        }
        Property(\ActivityEntity.$start) {
            LessThanComparator { date in Condition { $0.start < date } }
            GreaterThanComparator { date in Condition { $0.start > date } }
        }
        Property(\ActivityEntity.$distance) {
            LessThanComparator { length in Condition { $0.distance < length.converted(to: .meters).value } }
            GreaterThanComparator { length in Condition { $0.distance > length.converted(to: .meters).value } }
        }
        Property(\ActivityEntity.$duration) {
            LessThanComparator { time in Condition { $0.duration < time.converted(to: .seconds).value } }
            GreaterThanComparator { time in Condition { $0.duration > time.converted(to: .seconds).value } }
        }
        Property(\ActivityEntity.$name) {
            ContainsComparator { text in Condition { $0.name.localizedStandardContains(text) } }
        }
    }

    nonisolated(unsafe) static let sortingOptions = SortingOptions {
        SortableBy(\ActivityEntity.$start)
        SortableBy(\ActivityEntity.$distance)
        SortableBy(\ActivityEntity.$duration)
    }

    func entities(
        matching comparators: [Condition], mode: ComparatorMode, sortedBy: [EntityQuerySort<ActivityEntity>], limit: Int?
    ) async throws -> [ActivityEntity] {
        let isAll = mode == .and
        let orders = sortedBy.map { Order(value: Self.value($0.by), isAscending: $0.order == .ascending) }
        return try await find(comparators, isAll: isAll, orders, limit: limit)
    }

    @MainActor private func find(_ conditions: [Condition], isAll: Bool, _ orders: [Order], limit: Int?) async throws -> [ActivityEntity] {
        try await app.opened()
        var found = Self.select(app.training.activities, conditions, isAll: isAll)
        // The first order counts most, so it comes last.
        for order in orders.reversed() {
            found.sort { order.isAscending ? order.value($0) < order.value($1) : order.value($0) > order.value($1) }
        }
        return found.prefix(limit ?? found.count).map(ActivityEntity.init)
    }

    private struct Order: Sendable {
        var value: @Sendable (Activity) -> Double
        var isAscending: Bool
    }

    private static func value(_ property: PartialKeyPath<ActivityEntity>) -> @Sendable (Activity) -> Double {
        switch property {
        case \ActivityEntity.$distance: { $0.distance }
        case \ActivityEntity.$duration: { $0.duration }
        default: { $0.start.timeIntervalSince1970 }
        }
    }

    static func select(_ activities: [Activity], _ conditions: [Condition], isAll: Bool) -> [Activity] {
        guard !conditions.isEmpty else { return activities }
        return activities.filter { activity in
            isAll ? conditions.allSatisfy { $0.holds(activity) } : conditions.contains { $0.holds(activity) }
        }
    }
}

struct RaceQuery: EntityStringQuery {
    @Dependency private var app: AppContainer

    @MainActor func entities(for identifiers: [UUID]) async throws -> [RaceEntity] {
        try await app.opened()
        return app.personal.races.all.filter { identifiers.contains($0.id) }.map(RaceEntity.init)
    }

    @MainActor func entities(matching string: String) async throws -> [RaceEntity] {
        try await app.opened()
        return app.personal.races.all.filter {
            $0.title.localizedStandardContains(string) || $0.place.localizedStandardContains(string)
        }.map(RaceEntity.init)
    }

    /// What is ahead first, then what was.
    @MainActor func suggestedEntities() async throws -> [RaceEntity] {
        try await app.opened()
        let (races, now) = (app.personal.races.all, Calendar.trainingNow())
        return (races.upcoming(now: now) + races.past(now: now)).map(RaceEntity.init)
    }
}
