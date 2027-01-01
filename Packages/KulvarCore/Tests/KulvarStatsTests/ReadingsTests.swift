import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct ReadingsTests {
    @Test func fillsGapsFromTheRecording() {
        let track = Track(samples: [82, 0, 84].map { Track.Sample(time: .now, cadence: $0, power: $0, groundContact: 250) })
        var readings = Readings()
        readings.fill(from: track, sport: .run)
        #expect(readings.cadence == 166, "steps, without the pause")
        #expect(readings.groundContact == 250)
        #expect(readings.maxPower == 84)
        readings.cadence = 170
        readings.fill(from: track, sport: .run)
        #expect(readings.cadence == 170)
    }
}
