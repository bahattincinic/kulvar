import Foundation
import KulvarFIT
import KulvarModel

/// Opens what other apps and coaches send: Kulvar's own files, GPX, ZWO and FIT.
public enum WorkoutFiles {
    public static let ownExtension = "kulvarworkout"

    public enum Failure: Error, Equatable {
        case unknown
        /// It could be read but has no route and no steps.
        case empty
    }

    public static func data(for workout: Workout) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(workout)
    }

    /// The content decides, not the name: files from a chat often arrive renamed.
    public static func workout(from data: Data, name: String) throws(Failure) -> Workout {
        let title = (name as NSString).deletingPathExtension
        if var workout = try? JSONDecoder().decode(Workout.self, from: data) {
            // A new one, so that a file sent back does not replace the original.
            workout.id = UUID()
            return workout
        }
        if data.count > 12, data[data.startIndex + 8..<data.startIndex + 12].elementsEqual(".FIT".utf8) {
            if var workout = WorkoutFIT.workout(from: data) {
                if workout.title.isEmpty { workout.title = title }
                return workout
            }
            guard let track = try? Track(fit: data) else { throw .unknown }
            let points = track.samples.compactMap { sample -> Route.Point? in
                guard let latitude = sample.latitude, let longitude = sample.longitude else { return nil }
                return Route.Point(latitude: latitude, longitude: longitude, altitude: sample.altitude)
            }
            guard points.count > 1 else { throw .empty }
            return Workout(title: title, sport: .run, route: Route(points: points))
        }
        let reader = XMLWorkoutReader()
        guard let found = reader.read(data) else { throw .unknown }
        guard found.route != nil || !found.blocks.isEmpty else { throw .empty }
        var workout = found
        if workout.title.isEmpty { workout.title = title }
        return workout
    }
}

/// Reads GPX and ZWO, which are both XML.
private final class XMLWorkoutReader: NSObject, XMLParserDelegate {
    private enum Format { case gpx, zwo }

    private var format: Format?
    private var workout = Workout(title: "", sport: .run)
    private var text = ""
    private var path: [String] = []
    private var track: [Route.Point] = []
    private var planned: [Route.Point] = []
    private var waypoints: [(Route.Point, String)] = []
    private var isDistance = false

    func read(_ data: Data) -> Workout? {
        let parser = XMLParser(data: data)
        parser.delegate = self
        // Never fetch anything a file points to.
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), let format else { return nil }
        if format == .gpx {
            let points = (track.isEmpty ? planned : track).reduce(into: [Route.Point]()) { points, point in
                if let last = points.last, last.latitude == point.latitude, last.longitude == point.longitude { return }
                points.append(point)
            }
            if points.count > 1 {
                var route = Route(points: points)
                let distances = route.distances
                route.notes = waypoints.compactMap { place, text in
                    let nearest = points.indices.min { points[$0].distance(to: place) < points[$1].distance(to: place) }
                    // Further away it belongs to something else.
                    guard let nearest, points[nearest].distance(to: place) < 200, !text.isEmpty else { return nil }
                    return Route.Note(distance: distances[nearest], text: text)
                }.sorted { $0.distance < $1.distance }
                workout.route = route
            }
        }
        return workout
    }

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        if path.isEmpty { format = name == "gpx" ? .gpx : name == "workout_file" ? .zwo : nil }
        path.append(name)
        text = ""
        switch (format, name) {
        case (.gpx, "trkpt"), (.gpx, "rtept"), (.gpx, "wpt"):
            guard let latitude = attributes["lat"].flatMap(Double.init), let longitude = attributes["lon"].flatMap(Double.init),
                abs(latitude) <= 90, abs(longitude) <= 180
            else { return }
            let point = Route.Point(latitude: latitude, longitude: longitude)
            if name == "trkpt" {
                track.append(point)
            } else if name == "rtept" {
                planned.append(point)
            } else {
                waypoints.append((point, ""))
            }
        case (.zwo, "textevent"):
            guard let block = workout.blocks.indices.last, let step = workout.blocks[block].steps.indices.last,
                workout.blocks[block].steps[step].note.isEmpty
            else { return }
            workout.blocks[block].steps[step].note = attributes["message"] ?? ""
        case (.zwo, _) where path.dropLast().last == "workout": addBlock(name, attributes)
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        path.removeLast()
        let parent = path.last
        switch (format, parent, name) {
        case (.gpx, "trkpt", "ele"): if !track.isEmpty { track[track.count - 1].altitude = Double(value) }
        case (.gpx, "rtept", "ele"): if !planned.isEmpty { planned[planned.count - 1].altitude = Double(value) }
        case (.gpx, "wpt", "name"): if !waypoints.isEmpty { waypoints[waypoints.count - 1].1 = value }
        case (.gpx, "trk", "name"), (.gpx, "rte", "name"): workout.title = value
        case (.gpx, "metadata", "name"): if workout.title.isEmpty { workout.title = value }
        case (.gpx, "trk", "type"), (.gpx, "rte", "type"):
            workout.sport = value.contains("cycl") || value.contains("bik") || value == "1" ? .ride : .run
        case (.zwo, "workout_file", "name"): workout.title = value
        case (.zwo, "workout_file", "description"): workout.note = value
        case (.zwo, "workout_file", "sportType"): workout.sport = value == "run" ? .run : .ride
        case (.zwo, "workout_file", "durationType"): isDistance = value == "distance"
        default: break
        }
        text = ""
    }

    private func addBlock(_ name: String, _ attributes: [String: String]) {
        func number(_ keys: String...) -> Double? { keys.lazy.compactMap { attributes[$0].flatMap(Double.init) }.first }
        func length(_ value: Double) -> Workout.Length { isDistance ? .distance(value) : .time(value) }
        func step(_ kind: Workout.Kind, _ duration: Double?, _ low: Double?, _ high: Double?) -> Workout.Step? {
            guard let duration, duration > 0 else { return nil }
            let target: Workout.Target = low.map { .power(min($0, high ?? $0), max($0, high ?? $0)) } ?? .none
            return Workout.Step(kind, length(duration), target)
        }
        let duration = number("Duration")
        let steps: [Workout.Step?]
        var repeats = 1
        switch name {
        case "IntervalsT":
            repeats = Int(number("Repeat") ?? 1)
            steps = [
                step(.work, number("OnDuration"), number("OnPower", "PowerOnLow"), number("OnPower", "PowerOnHigh")),
                step(.recovery, number("OffDuration"), number("OffPower", "PowerOffLow"), number("OffPower", "PowerOffHigh")),
            ]
        case "Warmup": steps = [step(.warmUp, duration, number("PowerLow", "Power"), number("PowerHigh", "Power"))]
        case "Cooldown": steps = [step(.coolDown, duration, number("PowerLow", "Power"), number("PowerHigh", "Power"))]
        case "SteadyState", "Ramp":
            let (low, high) = (number("Power", "PowerLow"), number("Power", "PowerHigh"))
            steps = [step((high ?? 1) < 0.6 ? .recovery : .work, duration, low, high)]
        case "FreeRide", "MaxEffort": steps = [step(.work, duration, nil, nil)]
        default: return
        }
        let found = steps.compactMap { $0 }
        // A file from elsewhere could ask for a million repeats.
        if !found.isEmpty { workout.blocks.append(Workout.Block(repeats: min(repeats, 100), steps: found)) }
    }
}
