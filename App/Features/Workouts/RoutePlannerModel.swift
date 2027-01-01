import Foundation
import KulvarWorkouts
import Observation

/// A route while it is drawn: the draft, its heights, and the search for loops.
@MainActor @Observable
final class RoutePlannerModel {
    struct LoopSearch {
        var kilometres: Double
        var found: [[Route.Point]] = []
        var profiles: [RouteProfile] = []
        var active = 0
        /// Counts the searches: each looks in other directions.
        var turn = 0
        var isLooking = false
    }

    private let workout: Workout
    let original: [Route.Point]
    var draft: RouteDraft
    var title: String
    var loops: LoopSearch?
    /// The line with its heights, once they are read.
    private var measured: Route?
    private(set) var profile: RouteProfile?

    init(_ workout: Workout) {
        self.workout = workout
        let draft = workout.route.flatMap { $0.points.count > 1 ? RouteDraft($0) : nil } ?? RouteDraft(terrain: workout.route?.terrain ?? .run)
        self.draft = draft
        original = draft.points
        title = workout.title
    }

    var defaultTitle: String { String(localized: "\(Format.kilometres(draft.points.length)) route") }
    var canSave: Bool { draft.route != nil && loops == nil }

    /// Looks for the way of the next part that has none.
    func findNext(with finder: RouteFinder) async {
        guard let next = draft.next else { return }
        let way = try? await finder.way(from: next.start, to: next.end, on: draft.terrain)
        // Asked for something else by now.
        if !Task.isCancelled { draft.fill(next.id, with: way) }
    }

    func measure(with finder: RouteFinder) async {
        let points = draft.points
        guard points.count > 1 else { return (measured, profile) = (nil, nil) }
        let route = Route(points: await finder.withHeights(points))
        let profile = await inBackground { RouteProfile(route) }
        guard !Task.isCancelled else { return }
        (measured, self.profile) = (route, profile)
    }

    // MARK: - Loops

    func openLoops() { loops = LoopSearch(kilometres: draft.terrain.usualLengths[1]) }

    func searchAgain() {
        guard let search = loops else { return }
        loops = LoopSearch(kilometres: search.kilometres, turn: search.turn + 1, isLooking: true)
    }

    func useLoop() {
        guard let loops, loops.found.indices.contains(loops.active) else { return }
        draft.replace(with: loops.found[loops.active])
        self.loops = nil
    }

    /// `middle` is where to start without a point. `onFound` is called with every loop found so far.
    func lookForLoops(with finder: RouteFinder, middle: Route.Point?, onFound: ([Route.Point]) -> Void) async {
        guard let search = loops, search.turn > 0 else { return }
        /// The panel may have been closed, or the search begun anew.
        func isCurrent() -> Bool { !Task.isCancelled && loops?.turn == search.turn }
        guard let start = draft.pins.first?.point ?? middle else {
            loops?.isLooking = false
            return
        }
        // Each search turns the compass, so that asking again gives other roads.
        let stream = finder.loops(from: start, metres: search.kilometres * 1000, on: draft.terrain, turned: 20 + Double(search.turn - 1) * 47)
        for await loop in stream {
            guard isCurrent() else { return }
            loops?.found.append(loop)
            loops?.profiles.append(RouteProfile(Route(points: loop)))
            onFound(loops?.found.flatMap { $0 } ?? [])
        }
        if isCurrent() { loops?.isLooking = false }
    }

    // MARK: - Saving

    /// The workout with the route as it is drawn. Nil while a part of it has no way.
    func finished() -> Workout? {
        guard var route = draft.route else { return nil }
        // The same line, but with the heights of its straight parts.
        if let measured, measured.points.count == route.points.count,
            zip(measured.points, route.points).allSatisfy({ $0.latitude == $1.latitude && $0.longitude == $1.longitude })
        {
            route.points = measured.points
        }
        route.speed = workout.route?.speed
        var workout = workout
        workout.route = route
        workout.sport = route.terrain?.sport ?? .run
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        workout.title = title.isEmpty ? defaultTitle : title
        return workout
    }
}
