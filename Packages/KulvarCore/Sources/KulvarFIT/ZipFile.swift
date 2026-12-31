import Compression
import Foundation

/// Reads the entries of a ZIP one at a time, so a large one that is mapped from disk never has to fit in memory.
public struct ZipReader: Sendable {
    /// No single file in Kulvar's archives comes near this. It keeps a bad one from asking for all memory.
    private static let maximumEntrySize = 500_000_000

    private struct Location {
        var method: UInt16
        var packedSize: Int
        var size: Int
        var header: Int
    }

    private let archive: Data
    private let locations: [String: Location]
    /// In the order of the archive.
    public let names: [String]

    public init(_ archive: Data) throws {
        // Offsets count from zero, which the indices of a slice do not.
        let archive = archive.startIndex == 0 ? archive : Data(archive)
        guard let end = Self.endOfDirectory(archive) else { throw ZipError.notZip }
        var offset = archive.number(end + 16, 4)
        var locations: [String: Location] = [:]
        var names: [String] = []
        for _ in 0..<archive.number(end + 10, 2) {
            guard offset + 46 <= archive.count, archive.number(offset, 4) == 0x0201_4b50 else { throw ZipError.corrupted }
            let nameLength = archive.number(offset + 28, 2)
            guard offset + 46 + nameLength <= archive.count else { throw ZipError.corrupted }
            let name = String(decoding: archive[offset + 46..<offset + 46 + nameLength], as: UTF8.self)
            if locations[name] == nil { names.append(name) }
            locations[name] = Location(
                method: UInt16(archive.number(offset + 10, 2)), packedSize: archive.number(offset + 20, 4),
                size: archive.number(offset + 24, 4), header: archive.number(offset + 42, 4))
            offset += 46 + nameLength + archive.number(offset + 30, 2) + archive.number(offset + 32, 2)
        }
        self.archive = archive
        self.locations = locations
        self.names = names
    }

    /// The content of an entry, or nil when there is none of that name.
    public func read(_ name: String) throws -> Data? {
        guard let place = locations[name] else { return nil }
        guard place.header + 30 <= archive.count, place.size <= Self.maximumEntrySize else { throw ZipError.corrupted }
        let start = place.header + 30 + archive.number(place.header + 26, 2) + archive.number(place.header + 28, 2)
        guard start + place.packedSize <= archive.count else { throw ZipError.corrupted }
        let packed = archive[start..<start + place.packedSize]
        switch place.method {
        case 0: return Data(packed)
        case 8:
            guard place.size > 0 else { return Data() }
            var output = Data(count: place.size)
            let written = output.withUnsafeMutableBytes { target in
                packed.withUnsafeBytes { source in
                    source.isEmpty
                        ? 0
                        : compression_decode_buffer(
                            target.bindMemory(to: UInt8.self).baseAddress!, place.size,
                            source.bindMemory(to: UInt8.self).baseAddress!, source.count, nil, COMPRESSION_ZLIB)
                }
            }
            guard written == place.size else { throw ZipError.corrupted }
            return output
        default: throw ZipError.unsupportedCompression(place.method)
        }
    }

    private static func endOfDirectory(_ archive: Data) -> Int? {
        guard archive.count >= 22 else { return nil }
        return stride(from: archive.count - 22, through: max(0, archive.count - 22 - 65_535), by: -1)
            .first { archive.number($0, 4) == 0x0605_4b50 }
    }
}

/// Writes a ZIP piece by piece to wherever `output` takes it.
public struct ZipWriter {
    public struct TooLarge: Error {}

    private let output: (Data) throws -> Void
    private var offset = 0
    private var directory = Data()
    private var count = 0

    public init(output: @escaping (Data) throws -> Void) { self.output = output }

    /// Text is worth compressing. FIT files hardly get smaller, and are only stored.
    public mutating func add(_ content: Data, as name: String, compressed: Bool = false) throws {
        let packed = compressed ? Self.deflate(content) : nil
        let body = packed ?? content
        let name = Array(name.utf8)
        // Without the 64-bit extension, sizes have 32 bits and the count has 16.
        guard offset + body.count + name.count + 30 < Int(UInt32.max), content.count < Int(UInt32.max), count < 65_534
        else { throw TooLarge() }

        var shared = Data()  // the header fields both records have in common
        shared.append(contentsOf: [20, 0, 0, 8])  // names are UTF-8
        shared.little(packed == nil ? 0 : 8, 2)
        shared.append(contentsOf: [0, 0, 0x21, 0])  // 1 January 1980: the format has no "unknown"
        shared.little(CRC32.of(content), 4)
        shared.little(UInt32(body.count), 4)
        shared.little(UInt32(content.count), 4)
        shared.little(UInt32(name.count), 2)
        shared.little(0, 2)

        directory.append(contentsOf: [0x50, 0x4b, 1, 2, 20, 0])
        directory.append(shared)
        directory.append(Data(count: 10))
        directory.little(UInt32(offset), 4)
        directory.append(contentsOf: name)
        count += 1

        try write([0x50, 0x4b, 3, 4] + shared + name)
        try write(body)
    }

    public mutating func finish() throws {
        let start = offset
        try write(directory)
        var end = Data([0x50, 0x4b, 5, 6, 0, 0, 0, 0])
        end.little(UInt32(count), 2)
        end.little(UInt32(count), 2)
        end.little(UInt32(directory.count), 4)
        end.little(UInt32(start), 4)
        end.little(0, 2)
        try write(end)
    }

    private mutating func write(_ data: Data) throws {
        try output(data)
        offset += data.count
    }

    /// Nil when it would not get smaller.
    private static func deflate(_ content: Data) -> Data? {
        guard content.count > 64 else { return nil }
        var packed = Data(count: content.count)
        let written = packed.withUnsafeMutableBytes { target in
            content.withUnsafeBytes { source in
                compression_encode_buffer(
                    target.bindMemory(to: UInt8.self).baseAddress!, content.count,
                    source.bindMemory(to: UInt8.self).baseAddress!, content.count, nil, COMPRESSION_ZLIB)
            }
        }
        return written > 0 ? packed.prefix(written) : nil
    }
}

private enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { byte in
        (0..<8).reduce(UInt32(byte)) { value, _ in value >> 1 ^ (value & 1 == 1 ? 0xEDB8_8320 : 0) }
    }

    static func of(_ data: Data) -> UInt32 {
        table.withUnsafeBufferPointer { table in
            data.withUnsafeBytes { bytes in
                var crc = ~UInt32(0)
                for byte in bytes { crc = crc >> 8 ^ table[Int(UInt8(truncatingIfNeeded: crc) ^ byte)] }
                return ~crc
            }
        }
    }
}

extension Data {
    fileprivate mutating func little(_ value: UInt32, _ size: Int) {
        for index in 0..<size { append(UInt8(truncatingIfNeeded: value >> (8 * UInt32(index)))) }
    }

    fileprivate func number(_ offset: Int, _ size: Int) -> Int {
        guard offset >= 0, offset + size <= count else { return 0 }
        return (0..<size).reduce(0) { $0 | Int(self[offset + $1]) << (8 * $1) }
    }
}
