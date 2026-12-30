import Foundation

public enum FITError: Error, Equatable {
    case notFIT
    case undefinedMessage(local: UInt8)
}

/// One decoded data message: a global message number and its raw numeric fields.
package struct FITMessage {
    package var number: UInt16
    package var fields: [UInt8: Double]
    /// Names and notes.
    package var texts: [UInt8: String] = [:]
}

/// Reads the FIT container: headers, definitions and data messages. It knows nothing about what a
/// message means; see `Track.init(fit:)` for that. Array and developer fields are skipped.
package struct FITReader {
    private struct Field {
        var number: UInt8
        var size: Int
        var type: BaseType?
        var isText: Bool
    }

    private struct Definition {
        var number: UInt16
        var bigEndian: Bool
        var fields: [Field]
        var developerBytes: Int
    }

    private let bytes: [UInt8]
    private var definitions: [UInt8: Definition] = [:]
    private var lastTimestamp: UInt32 = 0

    static let timestampField: UInt8 = 253

    package init(_ data: Data) { bytes = [UInt8](data) }

    /// Decodes every message. A file cut off mid-record yields what came before the cut, because watches
    /// that run out of battery leave such files behind.
    package mutating func messages() throws -> [FITMessage] {
        var result: [FITMessage] = []
        var offset = 0
        // A FIT file may hold several files back to back.
        while offset + 12 <= bytes.count {
            let headerSize = Int(bytes[offset])
            guard headerSize >= 12, offset + headerSize <= bytes.count,
                Array(bytes[offset + 8..<offset + 12]) == Array(".FIT".utf8)
            else {
                if offset == 0 { throw FITError.notFIT }
                break
            }
            let dataSize = Int(unsigned(at: offset + 4, size: 4, bigEndian: false))
            let end = min(offset + headerSize + dataSize, bytes.count)
            definitions = [:]
            try readRecords(from: offset + headerSize, to: end, into: &result)
            offset = end + 2
        }
        if offset == 0 { throw FITError.notFIT }
        return result
    }

    private mutating func readRecords(from start: Int, to end: Int, into result: inout [FITMessage]) throws {
        var cursor = start
        while cursor < end {
            let header = bytes[cursor]
            cursor += 1
            if header & 0x80 != 0 {
                // Compressed timestamp header: 2 bits of local type, 5 bits of time offset.
                let offset = UInt32(header & 0x1F)
                let previous = lastTimestamp & 0x1F
                lastTimestamp = lastTimestamp &+ ((offset &- previous) & 0x1F)
                guard
                    var message = try readData(local: (header >> 5) & 0x03, cursor: &cursor, end: end)
                else { return }
                message.fields[Self.timestampField] = Double(lastTimestamp)
                result.append(message)
            } else if header & 0x40 != 0 {
                guard readDefinition(header: header, cursor: &cursor, end: end) else { return }
            } else {
                guard let message = try readData(local: header & 0x0F, cursor: &cursor, end: end)
                else { return }
                if let time = message.fields[Self.timestampField] { lastTimestamp = UInt32(time) }
                result.append(message)
            }
        }
    }

    private mutating func readDefinition(header: UInt8, cursor: inout Int, end: Int) -> Bool {
        guard cursor + 5 <= end else { return false }
        let bigEndian = bytes[cursor + 1] == 1
        let number = UInt16(unsigned(at: cursor + 2, size: 2, bigEndian: bigEndian))
        let count = Int(bytes[cursor + 4])
        cursor += 5
        guard cursor + count * 3 <= end else { return false }
        let fields = (0..<count).map { index in
            let at = cursor + index * 3
            return Field(
                number: bytes[at], size: Int(bytes[at + 1]), type: BaseType(rawValue: bytes[at + 2] & 0x1F),
                isText: bytes[at + 2] & 0x1F == 7)
        }
        cursor += count * 3

        var developerBytes = 0
        if header & 0x20 != 0 {
            guard cursor < end else { return false }
            let developerCount = Int(bytes[cursor])
            cursor += 1
            guard cursor + developerCount * 3 <= end else { return false }
            for index in 0..<developerCount { developerBytes += Int(bytes[cursor + index * 3 + 1]) }
            cursor += developerCount * 3
        }
        definitions[header & 0x0F] = Definition(
            number: number, bigEndian: bigEndian, fields: fields, developerBytes: developerBytes)
        return true
    }

    private func readData(local: UInt8, cursor: inout Int, end: Int) throws -> FITMessage? {
        guard let definition = definitions[local] else { throw FITError.undefinedMessage(local: local) }
        let size = definition.fields.reduce(definition.developerBytes) { $0 + $1.size }
        guard cursor + size <= end else { return nil }
        var fields: [UInt8: Double] = [:]
        var texts: [UInt8: String] = [:]
        var at = cursor
        for field in definition.fields {
            if let type = field.type, type.size == field.size,
                let value = value(at: at, type: type, bigEndian: definition.bigEndian)
            {
                fields[field.number] = value
            } else if field.isText {
                let text = String(decoding: bytes[at..<at + field.size].prefix { $0 != 0 }, as: UTF8.self)
                if !text.isEmpty { texts[field.number] = text }
            }
            at += field.size
        }
        cursor += size
        return FITMessage(number: definition.number, fields: fields, texts: texts)
    }

    private func value(at offset: Int, type: BaseType, bigEndian: Bool) -> Double? {
        let raw = unsigned(at: offset, size: type.size, bigEndian: bigEndian)
        guard raw != type.invalid else { return nil }
        switch type {
        case .sint8: return Double(Int8(truncatingIfNeeded: raw))
        case .sint16: return Double(Int16(truncatingIfNeeded: raw))
        case .sint32: return Double(Int32(truncatingIfNeeded: raw))
        case .sint64: return Double(Int64(truncatingIfNeeded: raw))
        case .float32: return Double(Float(bitPattern: UInt32(raw)))
        case .float64: return Double(bitPattern: raw)
        default: return Double(raw)
        }
    }

    private func unsigned(at offset: Int, size: Int, bigEndian: Bool) -> UInt64 {
        (0..<size).reduce(0) { result, index in
            result << 8 | UInt64(bytes[offset + (bigEndian ? index : size - 1 - index)])
        }
    }
}

/// FIT base types by their low five bits. Strings (7) and byte arrays (13) are not numbers, so they are absent.
enum BaseType: UInt8 {
    case enumeration = 0, sint8 = 1, uint8 = 2, sint16 = 3, uint16 = 4, sint32 = 5, uint32 = 6
    case float32 = 8, float64 = 9, uint8z = 10, uint16z = 11, uint32z = 12
    case sint64 = 14, uint64 = 15, uint64z = 16

    var size: Int {
        switch self {
        case .enumeration, .sint8, .uint8, .uint8z: 1
        case .sint16, .uint16, .uint16z: 2
        case .sint32, .uint32, .uint32z, .float32: 4
        case .float64, .sint64, .uint64, .uint64z: 8
        }
    }

    /// The bit pattern a device writes when it has no reading.
    var invalid: UInt64 {
        switch self {
        case .enumeration, .uint8: 0xFF
        case .sint8: 0x7F
        case .sint16: 0x7FFF
        case .uint16: 0xFFFF
        case .sint32: 0x7FFF_FFFF
        case .uint32, .float32: 0xFFFF_FFFF
        case .float64, .uint64: .max
        case .sint64: 0x7FFF_FFFF_FFFF_FFFF
        case .uint8z, .uint16z, .uint32z, .uint64z: 0
        }
    }
}
