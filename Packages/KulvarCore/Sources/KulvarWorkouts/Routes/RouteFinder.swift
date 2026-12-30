import CoreGraphics
import Foundation
import ImageIO
import KulvarConnect

/// Finds the way between places on the map. It asks two free community servers, so it is careful with them:
/// one request at a time, a second apart, and each stands in for the other when it is busy.
public actor RouteFinder {
    public enum Failure: Error { case noWay }

    private let transport: any HTTPTransport
    private let isPaced: Bool
    private var nextRequest = ContinuousClock.now
    private var tiles: [SIMD2<Int>: [UInt8]] = [:]

    public init(transport: any HTTPTransport = URLSessionTransport(), isPaced: Bool = true) {
        self.transport = transport
        self.isPaced = isPaced
    }

    /// The way from one point to the next, with heights.
    public func way(from start: Route.Point, to end: Route.Point, on terrain: Route.Terrain) async throws -> [Route.Point] {
        // BRouter knows bikes and trails best, Valhalla pavements. The first gets a second chance, because it drops requests when busy.
        let attempts: [Server] = terrain == .run ? [.valhalla, .valhalla, .brouter] : [.brouter, .brouter, .valhalla]
        for server in attempts {
            do {
                let points = try await ask(server, [start, end], terrain)
                if points.count > 1 { return await withHeights(points) }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
            }
        }
        throw Failure.noWay
    }

    /// Heights for points that have none. Without the height server the route still works, only without a profile.
    public func withHeights(_ points: [Route.Point]) async -> [Route.Point] {
        guard points.contains(where: { $0.altitude == nil }) else { return points }
        var result = points
        for index in points.indices where points[index].altitude == nil {
            guard let height = try? await height(of: points[index]) else { return points }
            result[index].altitude = height
        }
        return result
    }

    /// Loops of about `metres` that start and end at a place, up to three in different directions, as soon as each is found.
    public nonisolated func loops(from start: Route.Point, metres: Double, on terrain: Route.Terrain, turned: Double = 20) -> AsyncStream<[Route.Point]> {
        AsyncStream { stream in
            let task = Task {
                var found = 0
                // Five directions, because the sea or a motorway rules some of them out.
                for index in 0..<5 where found < 3 && !Task.isCancelled {
                    guard let loop = await self.loop(from: start, metres: metres, on: terrain, bearing: turned + Double(index) * 144) else { continue }
                    stream.yield(await self.withHeights(loop))
                    found += 1
                }
                stream.finish()
            }
            stream.onTermination = { _ in task.cancel() }
        }
    }

    private func loop(from start: Route.Point, metres: Double, on terrain: Route.Terrain, bearing: Double) async -> [Route.Point]? {
        var best: (points: [Route.Point], length: Double)?
        // Real paths wind, so it begins with a circle shorter than asked for.
        var radius = metres / (2 * .pi) * 0.8
        for round in 0..<5 {
            let centre = start.moved(radius, bearing: bearing)
            let corners = [90.0, 180, 270].map { centre.moved(radius, bearing: bearing + 180 + $0) }
            let places = [start] + corners + [start]
            var way = try? await ask(.valhalla, places, terrain)
            if way == nil, !Task.isCancelled { way = try? await ask(.brouter, places, terrain) }
            guard let points = way?.withoutDeadEnds(), points.count > 2 else { break }
            let length = points.length
            if best == nil || abs(length - metres) < abs(best!.length - metres) { best = (points, length) }
            // Later rounds ask for less, because each one costs the server work and the athlete a second.
            if abs(best!.length - metres) / metres < (round < 3 ? 0.05 : 0.1) { break }
            radius *= max(0.5, min(1.8, metres / max(length, metres / 4)))
        }
        guard let best, abs(best.length - metres) / metres <= 0.2, best.points.repeated <= 0.4 else { return nil }
        return best.points
    }

    // MARK: Servers

    private enum Server { case valhalla, brouter }

    private func ask(_ server: Server, _ places: [Route.Point], _ terrain: Route.Terrain) async throws -> [Route.Point] {
        switch server {
        case .valhalla:
            let body = ValhallaQuestion(places: places, terrain: terrain)
            var address = URLComponents(string: "https://valhalla1.openstreetmap.de/route")!
            address.queryItems = [URLQueryItem(name: "json", value: String(decoding: try JSONEncoder().encode(body), as: UTF8.self))]
            var request = URLRequest(url: address.url!)
            // What the people who run it ask of every app.
            request.setValue("kulvar", forHTTPHeaderField: "X-Client-Id")
            let answer = try JSONDecoder().decode(ValhallaAnswer.self, from: try await send(request))
            return answer.trip.legs.flatMap { Self.points(polyline: $0.shape) }
        case .brouter:
            let profile =
                switch terrain {
                case .run: "shortest"
                case .trail: "hiking-mountain"
                case .road: "fastbike"
                case .gravel: "gravel"
                case .mountain: "mtb"
                }
            func number(_ value: Double) -> String { String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value) }
            var address = URLComponents(string: "https://brouter.de/brouter")!
            address.queryItems = [
                URLQueryItem(name: "lonlats", value: places.map { "\(number($0.longitude)),\(number($0.latitude))" }.joined(separator: "|")),
                URLQueryItem(name: "profile", value: profile), URLQueryItem(name: "alternativeidx", value: "0"),
                URLQueryItem(name: "format", value: "geojson"),
            ]
            let answer = try JSONDecoder().decode(BRouterAnswer.self, from: try await send(URLRequest(url: address.url!)))
            return answer.features.first?.geometry.coordinates.compactMap {
                $0.count > 1 ? Route.Point(latitude: $0[1], longitude: $0[0], altitude: $0.count > 2 ? $0[2] : nil) : nil
            } ?? []
        }
    }

    private func send(_ request: URLRequest) async throws -> Data {
        if isPaced {
            // Reserved before waiting, so that two callers never get the same turn.
            let turn = max(ContinuousClock.now, nextRequest)
            nextRequest = turn + .seconds(1)
            try await Task.sleep(until: turn)
        }
        return try await fetch(request)
    }

    private func fetch(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 20
        request.setValue("Kulvar (+https://github.com/bahattincinic/kulvar)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await transport.send(request)
        guard (200..<300).contains(response.statusCode) else { throw HTTPFailure.status(response.statusCode) }
        return data
    }

    private struct ValhallaQuestion: Encodable {
        struct Place: Encodable { var lat, lon: Double; var type: String }
        struct Costs: Encodable { var pedestrian, bicycle: [String: Cost]? }
        enum Cost: Encodable {
            case number(Double), text(String)
            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                switch self {
                case .number(let value): try container.encode(value)
                case .text(let value): try container.encode(value)
                }
            }
        }

        var locations: [Place]
        var costing: String
        var costing_options: Costs
        var directions_type = "none"

        init(places: [Route.Point], terrain: Route.Terrain) {
            locations = places.enumerated().map {
                Place(lat: $1.latitude, lon: $1.longitude, type: $0 == 0 || $0 == places.count - 1 ? "break" : "through")
            }
            costing = terrain.isRide ? "bicycle" : "pedestrian"
            costing_options =
                switch terrain {
                case .run: Costs(pedestrian: ["walkway_factor": .number(0.8)])
                case .trail: Costs(pedestrian: ["max_hiking_difficulty": .number(3), "walkway_factor": .number(0.6), "use_roads": .number(0.1)])
                case .road: Costs(bicycle: ["bicycle_type": .text("Road"), "use_roads": .number(0.6)])
                case .gravel: Costs(bicycle: ["bicycle_type": .text("Cross"), "use_roads": .number(0.3)])
                case .mountain: Costs(bicycle: ["bicycle_type": .text("Mountain"), "use_roads": .number(0.1)])
                }
        }
    }

    private struct ValhallaAnswer: Decodable {
        struct Trip: Decodable { var legs: [Leg] }
        struct Leg: Decodable { var shape: String }
        var trip: Trip
    }

    private struct BRouterAnswer: Decodable {
        struct Feature: Decodable { var geometry: Geometry }
        struct Geometry: Decodable { var coordinates: [[Double]] }
        var features: [Feature]
    }

    /// Google's way to write a line as text, with six digits.
    static func points(polyline: String) -> [Route.Point] {
        var bytes = Array(polyline.utf8)[...]
        func next() -> Int? {
            var (value, shift) = (0, 0)
            while let byte = bytes.popFirst() {
                guard byte >= 63, shift < 60 else { return nil }
                value |= ((Int(byte) - 63) & 31) << shift
                shift += 5
                if byte < 95 { return value & 1 == 1 ? ~(value >> 1) : value >> 1 }
            }
            return nil
        }
        var points: [Route.Point] = []
        var (latitude, longitude) = (0, 0)
        while let down = next(), let across = next() {
            latitude += down
            longitude += across
            points.append(Route.Point(latitude: Double(latitude) / 1e6, longitude: Double(longitude) / 1e6))
        }
        return points
    }

    // MARK: Heights

    private static let zoom = 12
    private static let side = 256

    /// Read from pictures of the terrain, whose colours are heights, and smoothed between their pixels.
    private func height(of point: Route.Point) async throws -> Double {
        let world = Double((1 << Self.zoom) * Self.side)
        let sine = sin(point.latitude * .pi / 180)
        let x = (point.longitude + 180) / 360 * world - 0.5
        let y = (0.5 - log((1 + sine) / (1 - sine)) / (4 * .pi)) * world - 0.5
        let (left, top) = (Int(x.rounded(.down)), Int(y.rounded(.down)))
        let (right, down) = (x - Double(left), y - Double(top))
        let upper = try await pixel(left, top) * (1 - right) + pixel(left + 1, top) * right
        let lower = try await pixel(left, top + 1) * (1 - right) + pixel(left + 1, top + 1) * right
        return upper * (1 - down) + lower * down
    }

    private func pixel(_ x: Int, _ y: Int) async throws -> Double {
        let key = SIMD2(x / Self.side, y / Self.side)
        if tiles[key] == nil {
            let address = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/\(Self.zoom)/\(key.x)/\(key.y).png"
            let data = try await fetch(URLRequest(url: URL(string: address)!))
            // A long route crosses a few dozen; more than that are from routes drawn before.
            if tiles.count > 80 { tiles.removeAll() }
            tiles[key] = try Self.heights(png: data)
        }
        let index = ((y % Self.side) * Self.side + x % Self.side) * 3
        guard let tile = tiles[key], tile.count > index + 2 else { throw Failure.noWay }
        return Double(tile[index]) * 256 + Double(tile[index + 1]) + Double(tile[index + 2]) / 256 - 32_768
    }

    /// The plain red, green and blue of each pixel. No colour management, which would change the heights.
    static func heights(png: Data) throws -> [UInt8] {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            image.width == side, image.height == side, image.bitsPerComponent == 8, let data = image.dataProvider?.data as Data?
        else { throw Failure.noWay }
        let size = image.bitsPerPixel / 8
        guard size >= 3, data.count >= image.bytesPerRow * side else { throw Failure.noWay }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(side * side * 3)
        for row in 0..<side {
            for column in 0..<side {
                let start = data.startIndex + row * image.bytesPerRow + column * size
                bytes.append(contentsOf: data[start..<start + 3])
            }
        }
        return bytes
    }
}
