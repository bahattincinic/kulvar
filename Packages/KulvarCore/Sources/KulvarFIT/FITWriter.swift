import Foundation
import KulvarModel

/// Writes a minimal FIT activity file, for sources that have none and for the demo.
public enum FITWriter {
    public static func data(for track: Track) -> Data {
        var body = Data()
        body.define(0, FITProfile.record, recordFields)
        for sample in track.samples {
            body.append(0)
            body.put(sample.time)
            body.put(sample.latitude.flatMap { Int32(fitting: $0 / FITProfile.degreesPerSemicircle) }, .max)
            body.put(sample.longitude.flatMap { Int32(fitting: $0 / FITProfile.degreesPerSemicircle) }, .max)
            body.put(sample.altitude.flatMap { UInt16(fitting: ($0 + 500) * 5) }, .max)
            body.put(sample.distance.flatMap { UInt32(fitting: $0 * 100) }, .max)
            body.put(sample.speed.flatMap { UInt16(fitting: $0 * 1000) }, .max)
            body.put(sample.heartRate.flatMap { UInt8(fitting: $0) }, .max)
            body.put(sample.cadence.flatMap { UInt8(fitting: $0.rounded(.down)) }, .max)
            body.put(sample.power.flatMap { UInt16(fitting: $0) }, .max)
            body.put(sample.cadence.flatMap { UInt8(fitting: ($0 - $0.rounded(.down)) * 128) }, .max)
            body.put(sample.verticalOscillation.flatMap { UInt16(fitting: $0 * 100) }, .max)
            body.put(sample.groundContact.flatMap { UInt16(fitting: $0 * 10) }, .max)
            body.put(sample.verticalRatio.flatMap { UInt16(fitting: $0 * 10_000) }, .max)
            body.put(sample.contactBalance.flatMap { UInt16(fitting: $0 * 10_000) }, .max)
            body.put(sample.strideLength.flatMap { UInt16(fitting: $0 * 10_000) }, .max)
        }
        body.define(1, FITProfile.lap, lapFields)
        for lap in track.laps {
            body.append(1)
            body.put(lap.start)
            body.put(UInt32(fitting: lap.duration * 1000), .max)
            body.put(UInt32(fitting: lap.distance * 100), .max)
            body.put(lap.averageHeartRate.flatMap { UInt8(fitting: $0) }, .max)
            body.put(lap.averagePower.flatMap { UInt16(fitting: $0) }, .max)
            body.put(lap.ascent.flatMap { UInt16(fitting: $0) }, .max)
        }
        body.define(2, FITProfile.length, lengthFields)
        for length in track.lengths {
            body.append(2)
            body.put(length.start)
            body.put(UInt32(fitting: length.duration * 1000), .max)
            body.put(length.strokes.flatMap { UInt16(exactly: $0) }, .max)
            body.put(UInt8(1), .max)
        }

        return file(around: body)
    }

    /// Puts the header and checksums around a file's messages.
    package static func file(around body: Data) -> Data {
        var file = Data([14, 0x20])
        file.put(UInt16(2132), .max)
        file.put(UInt32(body.count), .max)
        file.append(contentsOf: Array(".FIT".utf8))
        file.put(crc(file), nil)
        file.append(body)
        file.put(crc(file), nil)
        return file
    }

    /// (field number, size, base type byte), in the order the values are written.
    private static let recordFields: [(UInt8, UInt8, UInt8)] = [
        (253, 4, 0x86), (0, 4, 0x85), (1, 4, 0x85), (2, 2, 0x84), (5, 4, 0x86), (6, 2, 0x84),
        (3, 1, 0x02), (4, 1, 0x02), (7, 2, 0x84), (53, 1, 0x02), (39, 2, 0x84), (41, 2, 0x84), (83, 2, 0x84), (84, 2, 0x84),
        (85, 2, 0x84),
    ]
    private static let lapFields: [(UInt8, UInt8, UInt8)] = [
        (2, 4, 0x86), (8, 4, 0x86), (9, 4, 0x86), (15, 1, 0x02), (19, 2, 0x84), (21, 2, 0x84),
    ]
    private static let lengthFields: [(UInt8, UInt8, UInt8)] = [
        (2, 4, 0x86), (4, 4, 0x86), (5, 2, 0x84), (12, 1, 0x00),
    ]

    private static func crc(_ data: Data) -> UInt16 {
        let table: [UInt16] = [
            0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
            0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400,
        ]
        return data.reduce(0) { crc, byte in
            var crc = crc
            for nibble in [byte & 0xF, byte >> 4] {
                crc = (crc >> 4) ^ table[Int(crc & 0xF)] ^ table[Int(nibble)]
            }
            return crc
        }
    }
}

extension FixedWidthInteger {
    /// Nil for what a field cannot hold, such as a heart rate of 300. It is then written as "no reading".
    package init?(fitting value: Double) { self.init(exactly: value.rounded()) }
}

extension Data {
    package mutating func define(_ local: UInt8, _ number: UInt16, _ fields: [(UInt8, UInt8, UInt8)]) {
        append(contentsOf: [0x40 | local, 0, 0])
        put(number, nil)
        append(UInt8(fields.count))
        for field in fields { append(contentsOf: [field.0, field.1, field.2]) }
    }

    package mutating func put(_ date: Date) {
        put(UInt32(exactly: (date.timeIntervalSince1970 - FITProfile.epoch).rounded(.down)), .max)
    }

    /// Appends a little-endian integer, or FIT's "no reading" value when it is nil.
    package mutating func put<Value: FixedWidthInteger>(_ value: Value?, _ invalid: Value?) {
        guard let value = value ?? invalid else { return }
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
