import Foundation

/// A bearer token and when it runs out, read from the token itself.
struct AccessToken {
    var value: String
    var expires: Date

    /// Garmin answers with the bare JWT as text. A JSON string or `access_token` object is accepted too.
    init?(response: Data) {
        var text = String(decoding: response, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if let json = try? JSONSerialization.jsonObject(with: response, options: .fragmentsAllowed) {
            text = json as? String ?? (json as? [String: Any])?["access_token"] as? String ?? text
        }
        let parts = text.split(separator: ".")
        guard parts.count == 3 else { return nil }
        value = text
        expires = Self.expiry(payload: parts[1]) ?? Date(timeIntervalSinceNow: 3600)
    }

    func isUsable(at now: Date) -> Bool { expires > now.addingTimeInterval(300) }

    private static func expiry(payload: Substring) -> Date? {
        var base64 = payload.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
            let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let seconds = claims["exp"] as? Double
        else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
}
