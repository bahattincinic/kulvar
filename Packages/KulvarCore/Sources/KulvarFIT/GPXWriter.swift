import Foundation
import KulvarModel

/// Writes a track as GPX 1.1 with Garmin's extension for heart rate and cadence, which most apps read.
public enum GPXWriter {
    /// Nil when the track has no positions, because GPX is made of them.
    public static func data(for track: Track, name: String, sport: Sport) -> Data? {
        var points = ""
        for sample in track.samples {
            guard let latitude = sample.latitude, let longitude = sample.longitude else { continue }
            points += "<trkpt lat=\"\(number(latitude, 7))\" lon=\"\(number(longitude, 7))\">"
            if let altitude = sample.altitude { points += "<ele>\(number(altitude, 1))</ele>" }
            points += "<time>\(sample.time.formatted(.iso8601))</time>"
            var extensions = ""
            if let power = sample.power { extensions += "<power>\(number(power, 0))</power>" }
            var body = ""
            if let rate = sample.heartRate { body += "<gpxtpx:hr>\(number(rate, 0))</gpxtpx:hr>" }
            if let cadence = sample.cadence { body += "<gpxtpx:cad>\(number(cadence, 0))</gpxtpx:cad>" }
            if !body.isEmpty { extensions += "<gpxtpx:TrackPointExtension>\(body)</gpxtpx:TrackPointExtension>" }
            if !extensions.isEmpty { points += "<extensions>\(extensions)</extensions>" }
            points += "</trkpt>\n"
        }
        guard !points.isEmpty else { return nil }
        return Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <gpx version="1.1" creator="Kulvar" xmlns="http://www.topografix.com/GPX/1/1" \
            xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">
            <trk><name>\(escape(name))</name><type>\(type(sport))</type><trkseg>
            \(points)</trkseg></trk>
            </gpx>

            """.utf8)
    }

    private static func type(_ sport: Sport) -> String {
        switch sport {
        case .run: "running"
        case .ride: "cycling"
        case .swim: "swimming"
        case .walk: "walking"
        default: "other"
        }
    }

    /// Always with a point, whatever the person's region writes.
    private static func number(_ value: Double, _ digits: Int) -> String {
        String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static func escape(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
    }
}
