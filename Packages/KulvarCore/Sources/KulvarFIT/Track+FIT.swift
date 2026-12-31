import Foundation
import KulvarModel

extension Track {
    /// Builds a track from the bytes of a FIT activity file.
    public init(fit data: Data) throws {
        var reader = FITReader(data)
        var track = Track()
        for message in try reader.messages() {
            switch message.number {
            case FITProfile.record: Sample(message).map { track.samples.append($0) }
            case FITProfile.lap: Lap(message).map { track.laps.append($0) }
            case FITProfile.length: PoolLength(message).map { track.lengths.append($0) }
            default: break
            }
        }
        self = track
    }
}

/// The few message and scale numbers of the public FIT profile that Kulvar needs.
enum FITProfile {
    static let session: UInt16 = 18
    static let lap: UInt16 = 19
    static let record: UInt16 = 20
    static let length: UInt16 = 101
    /// FIT counts seconds from 1989-12-31 00:00 UTC.
    static let epoch: TimeInterval = 631_065_600
    static let degreesPerSemicircle = 180.0 / 2_147_483_648.0

    static func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: epoch + seconds) }
}

extension Track.Sample {
    fileprivate init?(_ message: FITMessage) {
        let field = message.fields
        guard let time = field[253] else { return nil }
        self.init(
            time: FITProfile.date(time),
            latitude: field[0].map { $0 * FITProfile.degreesPerSemicircle },
            longitude: field[1].map { $0 * FITProfile.degreesPerSemicircle },
            altitude: (field[78] ?? field[2]).map { $0 / 5 - 500 },
            distance: field[5].map { $0 / 100 },
            speed: (field[73] ?? field[6]).map { $0 / 1000 },
            heartRate: field[3], cadence: field[4].map { $0 + (field[53] ?? 0) / 128 }, power: field[7],
            strideLength: field[85].map { $0 / 10_000 }, groundContact: field[41].map { $0 / 10 },
            contactBalance: field[84].map { $0 / 10_000 }, verticalOscillation: field[39].map { $0 / 100 },
            verticalRatio: field[83].map { $0 / 10_000 })
    }
}

extension Track.Lap {
    fileprivate init?(_ message: FITMessage) {
        let field = message.fields
        guard let start = field[2] else { return nil }
        self.init(
            start: FITProfile.date(start), duration: (field[8] ?? field[7] ?? 0) / 1000,
            distance: (field[9] ?? 0) / 100, averageHeartRate: field[15], averagePower: field[19],
            ascent: field[21])
    }
}

extension Track.PoolLength {
    fileprivate init?(_ message: FITMessage) {
        let field = message.fields
        let isActive = field[12] == 1
        guard isActive, let start = field[2] else { return nil }
        self.init(
            start: FITProfile.date(start), duration: (field[4] ?? field[3] ?? 0) / 1000,
            strokes: field[5].map { Int($0) })
    }
}
