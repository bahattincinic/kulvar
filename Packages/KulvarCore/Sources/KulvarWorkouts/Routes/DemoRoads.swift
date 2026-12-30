import CoreGraphics
import Foundation
import ImageIO
import KulvarConnect
import UniformTypeIdentifiers

/// Stands in for the route servers in the demo and in tests: winding roads everywhere, over gentle hills.
public struct DemoRoads: HTTPTransport {
    public init() {}

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let body: Data
        if let question = items.first(where: { $0.name == "json" })?.value {
            struct Question: Decodable {
                struct Place: Decodable { var lat, lon: Double }
                var locations: [Place]
            }
            let places = try JSONDecoder().decode(Question.self, from: Data(question.utf8)).locations
            let line = Self.road(places.map { Route.Point(latitude: $0.lat, longitude: $0.lon) })
            body = try JSONSerialization.data(withJSONObject: ["trip": ["legs": [["shape": Self.polyline(line)]]]])
        } else if let places = items.first(where: { $0.name == "lonlats" })?.value {
            let points = places.split(separator: "|").map { $0.split(separator: ",").compactMap { Double($0) } }
                .map { Route.Point(latitude: $0[1], longitude: $0[0]) }
            let line = Self.road(points).map { [$0.longitude, $0.latitude, Self.height($0)] }
            body = try JSONSerialization.data(withJSONObject: ["features": [["geometry": ["coordinates": line]]]])
        } else {
            let numbers = url.deletingPathExtension().pathComponents.suffix(2).compactMap { Int($0) }
            body = numbers.count == 2 ? Self.tile(numbers[0], numbers[1]) : Data()
        }
        return (body, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    static func height(_ point: Route.Point) -> Double { 120 + 45 * sin(point.latitude * 260) + 38 * cos(point.longitude * 210) }

    private static func road(_ places: [Route.Point]) -> [Route.Point] {
        var line: [Route.Point] = []
        for (start, end) in zip(places, places.dropFirst()) {
            let length = start.distance(to: end), count = max(2, Int(length / 60))
            let (up, across) = (end.latitude - start.latitude, end.longitude - start.longitude)
            for index in 0..<count {
                let share = Double(index) / Double(count)
                let bend = sin(share * .pi) * (sin(share * 13) * 0.05 + 0.06)
                let middle = start.mixed(with: end, share)
                line.append(Route.Point(latitude: middle.latitude + across * bend, longitude: middle.longitude - up * bend))
            }
        }
        return line + places.suffix(1)
    }

    static func polyline(_ points: [Route.Point]) -> String {
        var bytes: [UInt8] = []
        func write(_ number: Int) {
            var value = number < 0 ? ~(number << 1) : number << 1
            while value >= 32 {
                bytes.append(UInt8((value & 31 | 32) + 63))
                value >>= 5
            }
            bytes.append(UInt8(value + 63))
        }
        var last = (0, 0)
        for point in points {
            let next = (Int((point.latitude * 1e6).rounded()), Int((point.longitude * 1e6).rounded()))
            write(next.0 - last.0)
            write(next.1 - last.1)
            last = next
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func tile(_ x: Int, _ y: Int) -> Data {
        var bytes: [UInt8] = []
        let world = Double(256 << 12)
        for row in 0..<256 {
            for column in 0..<256 {
                let longitude = (Double(x * 256 + column) + 0.5) / world * 360 - 180
                let latitude = atan(sinh(.pi * (1 - 2 * (Double(y * 256 + row) + 0.5) / world))) * 180 / .pi
                let value = height(Route.Point(latitude: latitude, longitude: longitude)) + 32_768
                bytes += [UInt8(value / 256), UInt8(value.truncatingRemainder(dividingBy: 256)), UInt8(value.truncatingRemainder(dividingBy: 1) * 256)]
            }
        }
        let data = NSMutableData()
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
            let image = CGImage(
                width: 256, height: 256, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: 768, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
            let target = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return Data() }
        CGImageDestinationAddImage(target, image, nil)
        CGImageDestinationFinalize(target)
        return data as Data
    }
}
