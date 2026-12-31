import Foundation

public enum ZipError: Error, Equatable {
    case notZip
    case unsupportedCompression(UInt16)
    case corrupted
}

/// ZIPs with a single file in them, as Garmin sends its downloads and takes its uploads.
public enum ZipArchive {
    /// Returns the first entry whose name ends in `suffix`, ignoring case, or nil when there is none.
    public static func firstEntry(withSuffix suffix: String, in archive: Data) throws -> Data? {
        let reader = try ZipReader(archive)
        return try reader.names.first { $0.lowercased().hasSuffix(suffix.lowercased()) }.flatMap(reader.read)
    }

    /// Wraps one file without compressing it.
    public static func storing(_ content: Data, as name: String) -> Data {
        var archive = Data()
        var writer = ZipWriter { archive.append($0) }
        // One file from memory is never too large, and memory takes everything.
        try? writer.add(content, as: name)
        try? writer.finish()
        return archive
    }
}
