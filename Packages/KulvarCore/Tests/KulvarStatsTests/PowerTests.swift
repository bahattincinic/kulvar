import Foundation
import KulvarModel
import KulvarStats
import Testing

private let start = Date(timeIntervalSince1970: 1_760_000_000)

@Suite struct PowerTests {
    @Test func findsTheBestMinuteInsideASteadyRide() {
        let track = Track(
            samples: (0..<1200).map { .init(time: start + Double($0), power: (300..<360).contains($0) ? 400 : 200) })
        let bests = PowerCurve.bests(of: track)
        #expect(bests[60] == 400)
        #expect(bests[120] == 300)
        #expect(bests[1200] == 210)
        #expect(bests[1800] == nil, "longer than the ride")
    }

    @Test func aStopCountsAsZeroAndSparseSamplesAreHeld() {
        let sparse = Track(samples: (0..<30).map { .init(time: start + Double($0) * 4, power: 200) })
        #expect(PowerCurve.bests(of: sparse)[60] == 200)
        let stopped = Track(samples: [
            .init(time: start, power: 200), .init(time: start + 1, power: 200), .init(time: start + 121, power: 200),
        ])
        #expect(PowerCurve.bests(of: stopped)[120]! < 25)
    }

    @Test func noPowerMeansNoCurve() {
        #expect(PowerCurve.bests(of: Track(samples: [.init(time: start), .init(time: start + 60)])).isEmpty)
    }

    @Test func driftComparesTheHalves() throws {
        let track = Track(
            samples: (0...3600).map { .init(time: start + Double($0), heartRate: $0 < 1800 ? 140 : 154, power: 200) })
        #expect(abs(try #require(AerobicDrift.value(of: track, sport: .ride)) - (1 - 140.0 / 154)) < 1e-6)
        #expect(AerobicDrift.value(of: track, sport: .run) == nil, "no speed recorded")
        #expect(AerobicDrift.value(of: Track(samples: Array(track.samples.prefix(1200))), sport: .ride) == nil)
    }

    @Test func findsThePointsOfALap() {
        let profile = TrackProfile(Track(samples: (0..<100).map { .init(time: start + Double($0), distance: Double($0)) }))
        let points = profile.points(in: .init(start: start + 20, duration: 10, distance: 10))
        #expect(points.map(\.elapsed) == Array(stride(from: 20.0, through: 30, by: 1)))
    }
}
