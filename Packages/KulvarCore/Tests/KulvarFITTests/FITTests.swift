import Foundation
import KulvarModel
import Testing

@testable import KulvarFIT

private let start = Date(timeIntervalSince1970: 1_760_000_000)

@Suite struct FITTests {
    @Test func roundTripKeepsEveryReading() throws {
        let track = Track(
            samples: [
                .init(
                    time: start, latitude: 41.0151, longitude: -28.9795, altitude: -12.4, distance: 0,
                    speed: 3.21, heartRate: 142, cadence: 86, power: 251),
                .init(time: start + 1),
            ],
            laps: [.init(start: start, duration: 300.5, distance: 1000, averageHeartRate: 150, ascent: 12)],
            lengths: [.init(start: start, duration: 27.25, strokes: 18)])

        let read = try Track(fit: FITWriter.data(for: track))

        let first = try #require(read.samples.first)
        #expect(abs(first.latitude! - 41.0151) < 1e-6)
        #expect(abs(first.longitude! + 28.9795) < 1e-6)
        #expect(abs(first.altitude! + 12.4) < 0.11)
        #expect(first.speed == 3.21)
        #expect(first.heartRate == 142)
        #expect(first.power == 251)
        #expect(read.samples[1] == track.samples[1], "missing readings stay nil, not zero")
        #expect(read.laps == track.laps)
        #expect(read.lengths == track.lengths)
    }

    @Test func truncatedFileKeepsWhatWasRecorded() throws {
        let track = Track(samples: (0..<50).map { .init(time: start + Double($0), heartRate: 120) })
        let data = FITWriter.data(for: track)
        let read = try Track(fit: data.prefix(data.count - 200))
        #expect(read.samples.count > 30 && read.samples.count < 50)
    }

    @Test func compressedTimestampsRollOver() throws {
        // Heart rate only, with the time in the record header's five low bits.
        var body: [UInt8] = [0x40, 0, 0, 20, 0, 2, 253, 4, 0x86, 3, 1, 0x02]
        body += [0x00, 0x1E, 0, 0, 0x40, 100]  // time ends in 30
        body += [0x40, 0, 0, 20, 0, 1, 3, 1, 0x02]
        body += [0x80 | 31, 101, 0x80 | 1, 102]  // 31, then past 32 to 33
        var file: [UInt8] = [12, 0x10, 0, 0, UInt8(body.count), 0, 0, 0]
        file += Array(".FIT".utf8) + body + [0, 0]

        let samples = try Track(fit: Data(file)).samples
        #expect(samples.map(\.heartRate) == [100, 101, 102])
        #expect(samples[2].time.timeIntervalSince(samples[0].time) == 3)
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: FITError.notFIT) { try Track(fit: Data("<gpx></gpx> and more".utf8)) }
        #expect(throws: FITError.notFIT) { try Track(fit: Data()) }
    }
}

@Suite struct ZipTests {
    @Test func readsAStoredEntry() throws {
        let archive = ZipArchive.storing(Data("hello".utf8), as: "1_ACTIVITY.FIT")
        #expect(try ZipArchive.firstEntry(withSuffix: ".fit", in: archive) == Data("hello".utf8))
        #expect(try ZipArchive.firstEntry(withSuffix: ".gpx", in: archive) == nil)
    }

    @Test func readsADeflatedEntry() throws {
        // `zip` output of a file holding 40 times "kulvar ".
        let base64 =
            "UEsDBBQAAAAIAAAAIVzTa2sfDQAAABgBAAAFAAAAYS5maXTLLs0pSyxSyB6lUCkAUEsBAhQDFAAAAAgAAAAhXNNrax8NAAAAGAEAAAUAAAAAAAAAAAAAAIABAAAAAGEuZml0UEsFBgAAAAABAAEAMwAAADAAAAAAAA=="
        let archive = try #require(Data(base64Encoded: base64))
        let entry = try #require(try ZipArchive.firstEntry(withSuffix: ".fit", in: archive))
        #expect(String(decoding: entry, as: UTF8.self) == String(repeating: "kulvar ", count: 40))
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: ZipError.notZip) {
            try ZipArchive.firstEntry(withSuffix: ".fit", in: Data(repeating: 1, count: 64))
        }
    }
}
