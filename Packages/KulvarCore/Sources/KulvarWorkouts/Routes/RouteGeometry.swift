import Foundation

extension Route.Terrain {
    public var isRide: Bool { self != .run && self != .trail }
}

extension Route {
    public func point(at distance: Double) -> Point? { points.isEmpty ? nil : points.point(at: distance, distances) }
}

extension Route.Point {
    /// The point `metres` away in a direction, in degrees from north.
    func moved(_ metres: Double, bearing: Double) -> Route.Point {
        let angle = bearing * .pi / 180
        return Route.Point(
            latitude: latitude + metres * cos(angle) / 111_195,
            longitude: longitude + metres * sin(angle) / (111_195 * cos(latitude * .pi / 180)))
    }

    func mixed(with other: Route.Point, _ share: Double) -> Route.Point {
        let height: Double? =
            if let altitude, let end = other.altitude { altitude + (end - altitude) * share } else { altitude ?? other.altitude }
        return Route.Point(
            latitude: latitude + (other.latitude - latitude) * share, longitude: longitude + (other.longitude - longitude) * share,
            altitude: height)
    }

    /// The same place, whatever its height.
    func isAt(_ other: Route.Point) -> Bool { latitude == other.latitude && longitude == other.longitude }
}

/// Where a line comes closest to a place: between the points `index` and `index + 1`.
struct NearestPlace {
    var index: Int
    var point: Route.Point
    /// Metres from the place.
    var distance: Double
}

extension [Route.Point] {
    public var length: Double { zip(self, dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) } }

    func nearest(to place: Route.Point) -> NearestPlace? {
        guard count > 1 else { return nil }
        let squeeze = cos(place.latitude * .pi / 180)
        var best = (index: 0, share: 0.0, distance: Double.infinity)
        for index in 0..<count - 1 {
            let ax = (self[index].longitude - place.longitude) * squeeze, ay = self[index].latitude - place.latitude
            let dx = (self[index + 1].longitude - self[index].longitude) * squeeze, dy = self[index + 1].latitude - self[index].latitude
            let length = dx * dx + dy * dy
            let share = length > 0 ? Swift.max(0, Swift.min(1, -(ax * dx + ay * dy) / length)) : 0
            let distance = pow(ax + dx * share, 2) + pow(ay + dy * share, 2)
            if distance < best.distance { best = (index, share, distance) }
        }
        let point = self[best.index].mixed(with: self[best.index + 1], best.share)
        return NearestPlace(index: best.index, point: point, distance: point.distance(to: place))
    }

    /// The point at a distance from the start. `distances` are the running totals.
    func point(at distance: Double, _ distances: [Double]) -> Route.Point {
        guard distance > 0, let total = distances.last else { return self[0] }
        guard distance < total else { return self[count - 1] }
        var (low, high) = (0, count - 1)
        while high - low > 1 {
            let middle = (low + high) / 2
            if distances[middle] <= distance { low = middle } else { high = middle }
        }
        let span = distances[high] - distances[low]
        return self[low].mixed(with: self[high], span > 0 ? (distance - distances[low]) / span : 0)
    }

    /// Keeps the points that shape the line most, so that corners survive. Some devices take only a few hundred.
    func simplified(to most: Int) -> [Route.Point] {
        guard count > most, most > 1 else { return self }
        let squeeze = cos(self[0].latitude * .pi / 180)
        let flat = map { (x: $0.longitude * squeeze * 111_195, y: $0.latitude * 111_195) }
        var rank = [Double](repeating: 0, count: count)
        rank[0] = .infinity
        rank[count - 1] = .infinity
        var open = [(0, count - 1, Double.infinity)]
        while let (from, to, cap) = open.popLast() {
            guard to - from > 1 else { continue }
            let (dx, dy) = (flat[to].x - flat[from].x, flat[to].y - flat[from].y)
            let length = dx * dx + dy * dy
            var (farthest, at) = (-1.0, from + 1)
            for index in from + 1..<to {
                let (px, py) = (flat[index].x - flat[from].x, flat[index].y - flat[from].y)
                let share = length > 0 ? Swift.max(0, Swift.min(1, (px * dx + py * dy) / length)) : 0
                let distance = hypot(px - dx * share, py - dy * share)
                if distance > farthest { (farthest, at) = (distance, index) }
            }
            rank[at] = Swift.min(farthest, cap)
            open.append((from, at, rank[at]))
            open.append((at, to, rank[at]))
        }
        return indices.sorted { rank[$0] > rank[$1] }.prefix(most).sorted().map { self[$0] }
    }

    /// A straight line with a point every 25 metres, so that heights can be read along it.
    static func straight(from start: Route.Point, to end: Route.Point) -> [Route.Point] {
        let parts = Swift.max(1, Swift.min(500, Int((start.distance(to: end) / 25).rounded(.up))))
        return (0...parts).map { start.mixed(with: end, Double($0) / Double(parts)) }
    }

    // MARK: Loops

    /// Cuts dead ends: wherever the line goes out and comes straight back over itself.
    /// The way back may have a point more or less, so a few are compared.
    func withoutDeadEnds() -> [Route.Point] {
        var kept: [Route.Point] = []
        for point in self {
            if let last = kept.last, last.distance(to: point) < 0.5 { continue }
            let first = Swift.max(0, kept.count - 6)
            let turn = kept.count < 2 ? nil : (first..<kept.count - 1).first { kept[$0].distance(to: point) < 3 && kept.doublesBack(from: $0) }
            if let turn { kept.removeSubrange((turn + 1)...) } else { kept.append(point) }
        }
        return kept
    }

    private func doublesBack(from start: Int) -> Bool {
        let between = self[(start + 1)...]
        guard let far = between.max(by: { self[start].distance(to: $0) < self[start].distance(to: $1) }) else { return false }
        return between.allSatisfy { ([self[start], far].nearest(to: $0)?.distance ?? 0) < 5 }
    }

    /// The share of the line that runs over ground it already covered.
    var repeated: Double {
        guard let start = first else { return 0 }
        let distances = Route(points: self).distances
        let total = distances.last ?? 0
        let count = Swift.max(1, Int((total / 25).rounded()))
        let squeeze = cos(start.latitude * .pi / 180)
        var seen: [SIMD2<Int>: Double] = [:]
        var again = 0
        for index in 0...count {
            let distance = total * Double(index) / Double(count)
            let place = point(at: distance, distances)
            let cell = SIMD2(Int((place.longitude * squeeze * 111_195 / 30).rounded()), Int((place.latitude * 111_195 / 30).rounded()))
            if let first = seen[cell] { if distance - first > 200 { again += 1 } } else { seen[cell] = distance }
        }
        return Double(again) / Double(count + 1)
    }
}
