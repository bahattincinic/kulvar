import Foundation

/// A route while it is drawn: pins, and the line between each two of them. Every change can be undone.
public struct RouteDraft: Equatable, Sendable {
    public struct Pin: Identifiable, Equatable, Sendable {
        public var id = UUID()
        public var point: Route.Point
    }

    /// The line from one pin to the next.
    public struct Leg: Identifiable, Equatable, Sendable {
        public enum State: Equatable, Sendable { case looking, found, failed }

        public var id = UUID()
        /// Straight lines cross a park or water where no way is known.
        public var isStraight: Bool
        public var state: State
        public var points: [Route.Point]
    }

    private struct Drawing: Equatable, Sendable {
        var pins: [Pin] = []
        var legs: [Leg] = []
        var notes: [Route.Note] = []
        var terrain: Route.Terrain
    }

    private var now: Drawing
    private var past: [Drawing] = []
    private var future: [Drawing] = []
    /// Whether new lines follow roads and paths.
    public var followsRoads = true

    public init(terrain: Route.Terrain = .run) { now = Drawing(terrain: terrain) }

    /// Pins are spread along a finished route, so that moving one only changes the part around it.
    public init(_ route: Route) {
        now = Drawing(terrain: route.terrain ?? .run)
        replace(with: route.points, keepingNotes: route.notes)
        past = []
    }

    public var pins: [Pin] { now.pins }
    public var legs: [Leg] { now.legs }
    public var notes: [Route.Note] { now.notes }
    public var terrain: Route.Terrain { now.terrain }
    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }
    public var isLooking: Bool { now.legs.contains { $0.state == .looking } }
    public var hasFailed: Bool { now.legs.contains { $0.state == .failed } }

    public var points: [Route.Point] {
        now.legs.reduce(into: []) { points, leg in
            points += leg.points.drop { point in points.last?.isAt(point) == true }
        }
    }

    /// Nil until every line is found, so that nobody rides half a route.
    public var route: Route? {
        guard !now.legs.isEmpty, !isLooking, !hasFailed else { return nil }
        let points = points
        return points.count > 1 ? Route(points: points, notes: now.notes.sorted { $0.distance < $1.distance }, terrain: terrain) : nil
    }

    // MARK: Changing

    private mutating func change(_ change: (inout Drawing) -> Void) {
        past = past.suffix(99) + [now]
        future = []
        change(&now)
    }

    private func leg(from start: Route.Point, to end: Route.Point, isStraight: Bool? = nil) -> Leg {
        let isStraight = isStraight ?? !followsRoads
        return Leg(isStraight: isStraight, state: isStraight ? .found : .looking, points: isStraight ? .straight(from: start, to: end) : [start, end])
    }

    public mutating func add(_ point: Route.Point) {
        let leg = now.pins.last.map { self.leg(from: $0.point, to: point) }
        change {
            $0.pins.append(Pin(point: point))
            if let leg { $0.legs.append(leg) }
        }
    }

    public mutating func move(_ id: Pin.ID, to point: Route.Point) {
        guard let index = now.pins.firstIndex(where: { $0.id == id }) else { return }
        let before = index > 0 ? leg(from: now.pins[index - 1].point, to: point, isStraight: now.legs[index - 1].isStraight) : nil
        let after = index < now.legs.count ? leg(from: point, to: now.pins[index + 1].point, isStraight: now.legs[index].isStraight) : nil
        change {
            $0.pins[index].point = point
            if let before { $0.legs[index - 1] = before }
            if let after { $0.legs[index] = after }
        }
    }

    /// Adds a pin on the line without changing its shape, to pull it somewhere else.
    public mutating func insert(near place: Route.Point, within metres: Double) -> Pin.ID? {
        let hits = now.legs.enumerated().compactMap { index, leg in
            leg.state == .found ? leg.points.nearest(to: place).map { (index: index, hit: $0) } : nil
        }
        guard let (index, hit) = hits.min(by: { $0.hit.distance < $1.hit.distance }), hit.distance <= metres else { return nil }
        let pin = Pin(point: hit.point), old = now.legs[index]
        let first = Leg(isStraight: old.isStraight, state: .found, points: Array(old.points[...hit.index]) + [hit.point])
        let second = Leg(isStraight: old.isStraight, state: .found, points: [hit.point] + old.points[(hit.index + 1)...])
        change {
            $0.pins.insert(pin, at: index + 1)
            $0.legs.replaceSubrange(index...index, with: [first, second])
        }
        return pin.id
    }

    public mutating func remove(_ id: Pin.ID) {
        guard let index = now.pins.firstIndex(where: { $0.id == id }) else { return }
        let isInside = index > 0 && index < now.pins.count - 1
        let joint = isInside ? leg(from: now.pins[index - 1].point, to: now.pins[index + 1].point) : nil
        change {
            $0.pins.remove(at: index)
            if let joint {
                $0.legs.replaceSubrange(index - 1...index, with: [joint])
            } else if !$0.legs.isEmpty {
                $0.legs.remove(at: index == 0 ? 0 : index - 1)
            }
        }
    }

    /// Back to the start by another way.
    public mutating func closeLoop() {
        guard now.pins.count > 1, let first = now.pins.first else { return }
        add(first.point)
    }

    /// Back to the start by the same way.
    public mutating func goBack() {
        guard route != nil else { return }
        let back = now.legs.reversed().map { Leg(isStraight: $0.isStraight, state: .found, points: $0.points.reversed()) }
        let pins = now.pins.dropLast().reversed().map { Pin(point: $0.point) }
        change {
            $0.legs += back
            $0.pins += pins
        }
    }

    public mutating func reverse() {
        guard route != nil else { return }
        let length = points.length
        change {
            $0.pins.reverse()
            $0.legs = $0.legs.reversed().map { Leg(isStraight: $0.isStraight, state: .found, points: $0.points.reversed()) }
            $0.notes = $0.notes.map { Route.Note(distance: length - $0.distance, text: $0.text) }
        }
    }

    public mutating func clear() {
        guard !now.pins.isEmpty else { return }
        change { $0 = Drawing(terrain: $0.terrain) }
    }

    public mutating func setTerrain(_ terrain: Route.Terrain) {
        guard terrain != now.terrain else { return }
        let pins = now.pins
        change { drawing in
            drawing.terrain = terrain
            for index in drawing.legs.indices where !drawing.legs[index].isStraight {
                drawing.legs[index] = Leg(isStraight: false, state: .looking, points: [pins[index].point, pins[index + 1].point])
            }
        }
    }

    public mutating func setNote(_ text: String, at pin: Pin.ID) {
        guard let index = now.pins.firstIndex(where: { $0.id == pin }) else { return }
        let distance = now.legs.prefix(index).reduce(0) { $0 + $1.points.length }
        change {
            $0.notes.removeAll { abs($0.distance - distance) < 5 }
            if !text.isEmpty { $0.notes.append(Route.Note(distance: distance, text: text)) }
        }
    }

    public func note(at pin: Pin.ID) -> String {
        guard let index = now.pins.firstIndex(where: { $0.id == pin }) else { return "" }
        let distance = now.legs.prefix(index).reduce(0) { $0 + $1.points.length }
        return now.notes.first { abs($0.distance - distance) < 5 }?.text ?? ""
    }

    /// Takes over a suggested loop or the line of a file.
    public mutating func replace(with points: [Route.Point], keepingNotes notes: [Route.Note] = []) {
        guard points.count > 1 else { return }
        let distances = Route(points: points).distances, length = distances.last ?? 0
        let count = max(2, min(24, Int((length / 1500).rounded())))
        var cuts = [0]
        for part in 1..<count {
            if let index = distances.firstIndex(where: { $0 >= length * Double(part) / Double(count) }), index > cuts[cuts.count - 1],
                index < points.count - 1
            {
                cuts.append(index)
            }
        }
        cuts.append(points.count - 1)
        change {
            $0.pins = cuts.map { Pin(point: points[$0]) }
            $0.legs = zip(cuts, cuts.dropFirst()).map { Leg(isStraight: false, state: .found, points: Array(points[$0...$1])) }
            $0.notes = notes
        }
    }

    public mutating func undo() {
        guard let last = past.popLast() else { return }
        future.append(now)
        now = last
    }

    public mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(now)
        now = next
    }

    // MARK: Finding the way

    /// The next line that has to be asked for.
    public var next: (id: Leg.ID, start: Route.Point, end: Route.Point)? {
        now.legs.firstIndex { $0.state == .looking }.map { (now.legs[$0].id, now.pins[$0].point, now.pins[$0 + 1].point) }
    }

    /// Fills in an answer, in the history too: undoing must not ask again. Nil means that there is no way.
    public mutating func fill(_ id: Leg.ID, with points: [Route.Point]?) {
        func fill(_ drawing: inout Drawing) {
            guard let index = drawing.legs.firstIndex(where: { $0.id == id }) else { return }
            drawing.legs[index].state = points == nil ? .failed : .found
            if let points { drawing.legs[index].points = points }
        }
        fill(&now)
        for index in past.indices { fill(&past[index]) }
        for index in future.indices { fill(&future[index]) }
    }

    public mutating func retry() {
        for index in now.legs.indices where now.legs[index].state == .failed { now.legs[index].state = .looking }
    }

    public mutating func straightenFailed() {
        change { drawing in
            for index in drawing.legs.indices where drawing.legs[index].state == .failed {
                drawing.legs[index] = Leg(
                    isStraight: true, state: .found, points: .straight(from: drawing.pins[index].point, to: drawing.pins[index + 1].point))
            }
        }
    }
}
