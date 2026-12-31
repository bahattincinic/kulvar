import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct ReadingsTests {
    @Test func readsARunInUsefulUnits() {
        let json = Data(
            """
            {"averageRunningCadenceInStepsPerMinute": 166.4, "avgStrideLength": 110.8, "avgGroundContactTime": 260,
             "avgGroundContactBalance": 48.9, "avgVerticalOscillation": 10.35, "avgVerticalRatio": 9.7, "maxPower": 0,
             "minTemperature": 0, "maxTemperature": 4, "trainingEffectLabel": "TEMPO"}
            """.utf8)
        let readings = Readings(garmin: json, sport: .run)
        #expect(readings.cadence == 166.4)
        #expect(abs(readings.strideLength! - 1.108) < 1e-9)
        #expect(readings.groundContact == 260)
        #expect(abs(readings.contactBalance! - 0.489) < 1e-9)
        #expect(abs(readings.verticalRatio! - 0.097) < 1e-9)
        #expect(readings.maxPower == nil, "zero is no reading")
        #expect(readings.temperature == 0...4)
        #expect(readings.benefit == "TEMPO")
        #expect(!Readings(garmin: json, sport: .ride).hasRunningForm)
        #expect(Readings(garmin: Data(), sport: .run) == Readings())
    }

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
