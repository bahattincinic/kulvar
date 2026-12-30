import Foundation
import KulvarConnect
import Testing

@testable import KulvarWorkouts

struct RouteTests {
    private static let degree = 1 / 111_195.0

    /// A line straight north with a point every ten metres.
    private func hill(_ metres: Double, _ height: (Double) -> Double) -> Route {
        Route(points: stride(from: 0, through: metres, by: 10).map { Route.Point(latitude: $0 * Self.degree, longitude: 30, altitude: height($0)) })
    }

    private func place(_ x: Double, _ y: Double) -> Route.Point { Route.Point(latitude: y * Self.degree, longitude: 30 + x * Self.degree) }

    // MARK: Effort

    @Test func slopesCostTime() {
        #expect(RouteProfile.runFactor(0) == 1)
        #expect((1.5...1.8).contains(RouteProfile.runFactor(0.1)))
        #expect(RouteProfile.runFactor(-0.1) == 0.88)
        #expect(RouteProfile.runFactor(-0.4) > 1)
        #expect(abs(RouteProfile.speed(30 / 3.6, on: 0, terrain: .road) * 3.6 - 30) < 0.1)
        #expect((7...13).contains(RouteProfile.speed(30 / 3.6, on: 0.08, terrain: .road) * 3.6))
        #expect(RouteProfile.speed(30 / 3.6, on: -0.08, terrain: .road) * 3.6 <= 55)
        #expect(abs(RouteProfile(hill(5000) { _ in 100 }).duration(speed: 1000 / 300, terrain: .run) - 1500) < 5)
    }

    @Test func hillsAreFoundAndBumpsAreNot() {
        let one = RouteProfile(hill(4000) { 100 + max(0, min(2000, $0 - 1000)) * 0.06 }).climbs(isRide: false)
        #expect(one.count == 1)
        #expect((750...1100).contains(one[0].start))
        #expect(one[0].gain > 110)
        #expect(RouteProfile(hill(4000) { 100 + 40 * (1 - cos($0 / 2000 * 2 * .pi)) }).climbs(isRide: false).count == 2)
        #expect(RouteProfile(hill(4000) { 100 + sin($0 / 100) * 4 }).climbs(isRide: false).isEmpty)
        #expect(RouteProfile(hill(5000) { $0 * 0.07 }).climbs(isRide: true).first?.category == "2")
        #expect(abs(RouteProfile(hill(5000) { $0 * 0.07 }).gain - 350) < 5)
        #expect(RouteProfile(Route(points: [place(0, 0), place(0, 1500)])).samples.isEmpty)
    }

    // MARK: Lines

    @Test func deadEndsAreCutAndBlocksStay() {
        let line = [place(0, 0), place(0, 100), place(40, 100), place(100, 100), place(200, 100), place(70, 100), place(0, 100), place(0, 200)]
        #expect(line.withoutDeadEnds() == [place(0, 0), place(0, 100), place(0, 200)])
        let block = [place(0, 0), place(0, 100), place(100, 100), place(100, 0), place(0, 0)]
        #expect(block.withoutDeadEnds() == block)
        let out = hill(1000) { _ in 0 }.points
        #expect(out.repeated == 0)
        #expect((out + out.reversed()).repeated > 0.35)
    }

    @Test func aShorterFileKeepsItsCorners() throws {
        let line = (0...100).map { place(Double($0), 0) } + (1...100).map { place(100, Double($0)) }
        #expect(line.simplified(to: 3) == [place(0, 0), place(100, 0), place(100, 100)])
        let route = Route(points: line, notes: [.init(distance: 100, text: "Water & gel")])
        let read = try #require(try WorkoutFiles.workout(from: route.gpx(name: "Park <1>", sport: .ride, most: 50), name: "x.gpx").route)
        #expect(read.points.count == 50)
        #expect(read.notes.first?.text == "Water & gel")
        #expect(abs((read.notes.first?.distance ?? 0) - 100) < 1)
    }

    // MARK: Finding the way

    /// Answers with what a test wants and remembers what was asked.
    private actor Server: HTTPTransport {
        var asked: [String] = []
        let answer: @Sendable (URLRequest) -> Int
        init(_ answer: @escaping @Sendable (URLRequest) -> Int) { self.answer = answer }
        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            asked.append(request.url!.host()!)
            let status = answer(request)
            if status == 200 { return try await DemoRoads().send(request) }
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test func theOtherServerStandsIn() async throws {
        let server = Server { $0.url!.host()!.contains("brouter") ? 400 : 200 }
        let finder = RouteFinder(transport: server, isPaced: false)
        let way = try await finder.way(from: place(0, 0), to: place(0, 1000), on: .gravel)
        #expect(way.count > 5)
        let asked = await server.asked
        #expect(asked.prefix(3) == ["brouter.de", "brouter.de", "valhalla1.openstreetmap.de"])
        // Its line comes without heights, so they are read from the terrain.
        let height = try #require(way[3].altitude)
        #expect(abs(height - DemoRoads.height(way[3])) < 1)
    }

    @Test func aRouteNeedsNoHeightsButAWay() async throws {
        let flat = RouteFinder(transport: Server { $0.url!.host()!.contains("amazonaws") ? 503 : 200 }, isPaced: false)
        #expect(try await flat.way(from: place(0, 0), to: place(0, 1000), on: .run).allSatisfy { $0.altitude == nil })
        let down = RouteFinder(transport: Server { _ in 500 }, isPaced: false)
        await #expect(throws: RouteFinder.Failure.self) { try await down.way(from: place(0, 0), to: place(0, 1000), on: .run) }
        for await _ in down.loops(from: place(0, 0), metres: 5000, on: .run) { Issue.record("a loop without roads") }
    }

    @Test func loopsHaveTheLengthAskedFor() async {
        var lengths: [Double] = []
        for await loop in RouteFinder(transport: DemoRoads(), isPaced: false).loops(from: place(0, 0), metres: 10_000, on: .run) {
            #expect(loop.first?.isAt(loop.last!) == true)
            lengths.append(loop.length)
        }
        #expect(lengths.count == 3)
        #expect(lengths.allSatisfy { abs($0 - 10_000) < 600 }, "\(lengths)")
    }

    // MARK: Drawing

    private func found(_ draft: inout RouteDraft) {
        while let next = draft.next { draft.fill(next.id, with: [next.start, next.start.mixed(with: next.end, 0.5), next.end]) }
    }

    @Test func aDrawingIsChangedAndUndone() throws {
        var draft = RouteDraft()
        for y in [0.0, 1000, 2000] { draft.add(place(0, y)) }
        #expect(draft.route == nil)
        found(&draft)
        #expect(abs(try #require(draft.route).length - 2000) < 1)
        draft.setNote("Water", at: draft.pins[1].id)
        #expect(draft.note(at: draft.pins[1].id) == "Water")

        draft.move(draft.pins[2].id, to: place(1000, 1000))
        #expect(draft.legs[0].state == .found)
        #expect(draft.legs[1].state == .looking)
        draft.undo()
        // Known lines come back without asking again.
        #expect(draft.next == nil)
        draft.goBack()
        #expect(abs(try #require(draft.route).length - 4000) < 1)
        draft.undo()
        draft.reverse()
        #expect(draft.route?.notes.first.map { abs($0.distance - 1000) < 1 } == true)
        draft.remove(draft.pins[1].id)
        #expect(draft.pins.count == 2)
        #expect(draft.legs.count == 1)
        draft.fill(draft.next!.id, with: nil)
        #expect(draft.hasFailed)
        draft.straightenFailed()
        #expect(draft.route != nil)
        draft.clear()
        draft.undo()
        draft.redo()
        #expect(draft.pins.isEmpty)
    }

    @Test func aPinOnTheLineKeepsItsShape() throws {
        var draft = RouteDraft()
        draft.add(place(0, 0))
        draft.add(place(0, 1000))
        found(&draft)
        let length = draft.route!.length
        let far = draft.insert(near: place(400, 300), within: 50)
        #expect(far == nil)
        let near = draft.insert(near: place(20, 300), within: 50)
        let id = try #require(near)
        #expect(draft.pins[1].id == id)
        #expect(abs(draft.route!.length - length) < 0.01)
    }

    @Test func aFileBecomesADrawing() {
        let route = hill(12_000) { _ in 10 }
        let draft = RouteDraft(route)
        #expect(draft.pins.count == 9)
        #expect(draft.route?.points == route.points)
        #expect(!draft.canUndo)
    }
}
