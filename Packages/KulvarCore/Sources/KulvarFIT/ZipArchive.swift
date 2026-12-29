import Compression
import Foundation

public enum ZipError: Error, Equatable {
    case notZip
    case unsupportedCompression(UInt16)
    case corrupted
}

/// Just enough ZIP to open Garmin's downloads, which wrap one activity file each.
public enum ZipArchive {
    private static let maximumEntrySize = 200_000_000

    /// Returns the first entry whose name ends in `suffix`, ignoring case, or nil when there is none.
    public static func firstEntry(withSuffix suffix: String, in archive: Data) throws -> Data? {
        let bytes = [UInt8](archive)
        guard let end = endOfDirectory(bytes) else { throw ZipError.notZip }
        var offset = int(bytes, end + 16, 4)
        for _ in 0..<int(bytes, end + 10, 2) {
            guard offset + 46 <= bytes.count, int(bytes, offset, 4) == 0x0201_4b50 else {
                throw ZipError.corrupted
            }
            let nameLength = int(bytes, offset + 28, 2)
            guard offset + 46 + nameLength <= bytes.count else { throw ZipError.corrupted }
            let name = String(decoding: bytes[offset + 46..<offset + 46 + nameLength], as: UTF8.self)
            if name.lowercased().hasSuffix(suffix.lowercased()) {
                return try entry(bytes, directoryOffset: offset)
            }
            offset += 46 + nameLength + int(bytes, offset + 30, 2) + int(bytes, offset + 32, 2)
        }
        return nil
    }

    /// Wraps one file without compressing it.
    public static func storing(_ content: Data, as name: String) -> Data {
        let name = Array(name.utf8)
        var shared = Data()  // the header fields both records have in common
        shared.append(contentsOf: [20, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        shared.little(crc32(content), 4)
        shared.little(UInt32(content.count), 4)
        shared.little(UInt32(content.count), 4)
        shared.little(UInt32(name.count), 2)
        shared.little(0, 2)

        var archive = Data([0x50, 0x4b, 3, 4])
        archive.append(shared)
        archive.append(contentsOf: name)
        archive.append(content)
        let directory = archive.count
        archive.append(contentsOf: [0x50, 0x4b, 1, 2, 20, 0])
        archive.append(shared)
        archive.append(Data(count: 14))
        archive.append(contentsOf: name)
        let directorySize = archive.count - directory
        archive.append(contentsOf: [0x50, 0x4b, 5, 6, 0, 0, 0, 0, 1, 0, 1, 0])
        archive.little(UInt32(directorySize), 4)
        archive.little(UInt32(directory), 4)
        archive.little(0, 2)
        return archive
    }

    private static func entry(_ bytes: [UInt8], directoryOffset: Int) throws -> Data {
        let method = UInt16(int(bytes, directoryOffset + 10, 2))
        let packedSize = int(bytes, directoryOffset + 20, 4)
        let size = int(bytes, directoryOffset + 24, 4)
        let header = int(bytes, directoryOffset + 42, 4)
        guard header + 30 <= bytes.count, size <= maximumEntrySize else { throw ZipError.corrupted }
        let start = header + 30 + int(bytes, header + 26, 2) + int(bytes, header + 28, 2)
        guard start + packedSize <= bytes.count else { throw ZipError.corrupted }
        let packed = Array(bytes[start..<start + packedSize])
        switch method {
        case 0: return Data(packed)
        case 8:
            guard size > 0 else { return Data() }
            var output = [UInt8](repeating: 0, count: size)
            let written = compression_decode_buffer(
                &output, size, packed, packed.count, nil, COMPRESSION_ZLIB)
            guard written == size else { throw ZipError.corrupted }
            return Data(output)
        default: throw ZipError.unsupportedCompression(method)
        }
    }

    private static func endOfDirectory(_ bytes: [UInt8]) -> Int? {
        guard bytes.count >= 22 else { return nil }
        let earliest = max(0, bytes.count - 22 - 65_535)
        return stride(from: bytes.count - 22, through: earliest, by: -1)
            .first { int(bytes, $0, 4) == 0x0605_4b50 }
    }

    private static func int(_ bytes: [UInt8], _ offset: Int, _ size: Int) -> Int {
        guard offset + size <= bytes.count else { return 0 }
        return (0..<size).reduce(0) { $0 | Int(bytes[offset + $1]) << (8 * $1) }
    }

    private static func crc32(_ data: Data) -> UInt32 {
        ~data.reduce(~UInt32(0)) { crc, byte in
            (0..<8).reduce(crc ^ UInt32(byte)) { value, _ in value >> 1 ^ (value & 1 == 1 ? 0xEDB8_8320 : 0) }
        }
    }
}

extension Data {
    fileprivate mutating func little(_ value: UInt32, _ size: Int) {
        for index in 0..<size { append(UInt8(truncatingIfNeeded: value >> (8 * UInt32(index)))) }
    }
}
