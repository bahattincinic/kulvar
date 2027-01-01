import Foundation
import KulvarModel
import KulvarStats
import MCP

// Tools about single activities, records and power.

extension Toolbox {
    static let list = ToolSpec(
        name: "list_activities", title: "List activities",
        description: """
            Finds activities by date, sport, or text in the name or place. Gives a summary of each, with the id that \
            get_activity needs.
            """,
        properties: [
            "from": Schema.day("First day to include."), "to": Schema.day("Last day to include."),
            "sport": Schema.choice(Sport.self, "Only this sport."),
            "query": Schema.text("Text to look for in the name or place."),
            "sort": Schema.choice(Order.self, "Default: newest."),
            "limit": Schema.integer(1...100, "Default: 20."), "offset": Schema.integer(0...1_000_000, "How many to skip."),
        ]
    ) { toolbox, arguments in
        let words = toolbox.words
        let limit = try arguments.integer("limit", default: 20, in: 1...100)
        let offset = try arguments.integer("offset", default: 0, in: 0...1_000_000)
        let from = try arguments.day("from") ?? .distantPast
        let end = try arguments.day("to")?.addingTimeInterval(86_400) ?? .distantFuture
        let query = arguments.string("query")?.trimmingCharacters(in: .whitespaces) ?? ""
        var found = toolbox.activities(try arguments.choice("sport", Sport.self)).filter { activity in
            activity.localStart >= from && activity.localStart < end
                && (query.isEmpty
                    || [activity.name, activity.locationName ?? ""].contains { $0.localizedStandardContains(query) })
        }
        switch try arguments.choice("sort", Order.self) ?? .newest {
        case .newest: break
        case .oldest: found.reverse()
        case .longest: found.sort { $0.distance > $1.distance }
        case .duration: found.sort { $0.duration > $1.duration }
        case .climb: found.sort { $0.elevationGain > $1.elevationGain }
        case .load: found.sort { toolbox.load.values[$0.id] ?? 0 > toolbox.load.values[$1.id] ?? 0 }
        }
        let page = found.dropFirst(offset).prefix(limit)
        let facts = Facts.object([
            "found": .int(found.count), "total_of_all_found": Facts.totals(Totals(found)),
            "activities": .array(page.map { Facts.activity($0, load: toolbox.load) }),
            "next_offset": offset + page.count < found.count ? .int(offset + page.count) : nil,
        ])
        var view = ViewModel(
            title: words("Activities", "Aktiviteler"), figure: words.number(Double(found.count)),
            sentence: "\(words.duration(Totals(found).duration)) · \(words.value(Totals(found).distance, of: .distance))")
        view.rows = page.prefix(20).map(toolbox.row)
        return Answer(facts, view)
    }

    enum Order: String, CaseIterable { case newest, oldest, longest, duration, climb, load }

    static let activity = ToolSpec(
        name: "get_activity", title: "One activity",
        description: """
            Everything about one activity: summary, laps or pool lengths, best power for each duration, and heart rate \
            drift. The user sees its route shape and charts.
            """,
        properties: ["id": ["type": "integer", "description": "From list_activities."]], required: ["id"]
    ) { toolbox, arguments in
        let activity = try toolbox.find(try arguments.id())
        let track = try await toolbox.source.track(activity)
        let bests = track.map(PowerCurve.bests) ?? [:]
        let drift = track.flatMap { AerobicDrift.value(of: $0, sport: activity.sport) }
        let facts = Facts.object([
            "summary": Facts.activity(activity, load: toolbox.load),
            "recording": track == nil ? .string(toolbox.missingRecording) : nil,
            "laps": track.map { .array($0.laps.enumerated().map { Facts.lap($1, number: $0 + 1, sport: activity.sport) }) },
            "pool_lengths": track.flatMap { track in
                track.lengths.isEmpty
                    ? nil
                    : .array(
                        track.lengths.map {
                            Facts.object(["duration_s": Facts.number($0.duration, digits: 1), "strokes": $0.strokes.map { .int($0) }])
                        })
            },
            "best_power_w": bests.isEmpty ? nil : Facts.power(bests),
            "hr_drift_percent": Facts.number(drift.map { $0 * 100 }, digits: 1),
        ])
        return Answer(facts, toolbox.view(of: activity, track))
    }

    static let samples = ToolSpec(
        name: "get_activity_samples", title: "Recording of an activity",
        description: """
            The recording of one activity as columns: seconds, distance, altitude, gradient, speed, heart rate and power, \
            thinned out evenly. Use it to look at pacing, intervals or a climb. Positions are never included.
            """,
        properties: [
            "id": ["type": "integer", "description": "From list_activities."],
            "from_s": Schema.integer(0...1_000_000, "Start, in seconds since the activity began. Default: 0."),
            "to_s": Schema.integer(1...1_000_000, "End, in seconds. Default: the end of the activity."),
            "points": Schema.integer(10...500, "How many rows at most. Default: 120."),
        ], required: ["id"]
    ) { toolbox, arguments in
        let activity = try toolbox.find(try arguments.id())
        let from = try arguments.integer("from_s", default: 0, in: 0...1_000_000)
        let to = try arguments.integer("to_s", default: 1_000_000, in: 1...1_000_000)
        let count = try arguments.integer("points", default: 120, in: 10...500)
        guard from < to else { throw Refusal("from_s must be smaller than to_s.") }
        guard let track = try await toolbox.source.track(activity) else { throw Refusal(toolbox.missingRecording) }
        guard let start = track.samples.first?.time else { throw Refusal("This recording is empty.") }
        let part = Track(
            samples: track.samples.filter { (Double(from)...Double(to)).contains($0.time.timeIntervalSince(start)) })
        let shift = part.samples.first.map { $0.time.timeIntervalSince(start) } ?? 0
        let points = TrackProfile(part, maximumPoints: count).points
        func column(_ value: (TrackProfile.Point) -> Value?) -> Value? {
            let values = points.map(value)
            return values.contains { $0 != nil } ? .array(values.map { $0 ?? .null }) : nil
        }
        return Answer(
            Facts.object([
                "id": .int(Int(activity.id)), "sport": .string(activity.sport.rawValue), "rows": .int(points.count),
                "elapsed_s": column { Facts.number($0.elapsed + shift) },
                "distance_m": column { Facts.number($0.distance) },
                "altitude_m": column { Facts.number($0.altitude) },
                "gradient_percent": column { Facts.number($0.gradient.map { $0 * 100 }, digits: 1) },
                "speed_kmh": column { Facts.number($0.speed.map { $0 * 3.6 }, digits: 1) },
                "heart_rate": column { Facts.number($0.heartRate) },
                "power_w": column { Facts.number($0.power) },
            ]))
    }

    static let records = ToolSpec(
        name: "get_records", title: "Personal records",
        description: """
            The best ever and the best of each year: fastest times over set distances, best power for set durations, \
            longest and hilliest. Older activities can lack the times and power, because not every recording has them.
            """,
        properties: ["sport": Schema.choice(Sport.self, "run, ride or swim. Default: all three.")]
    ) { toolbox, arguments in
        let words = toolbox.words
        let sport = try arguments.choice("sport", Sport.self)
        let entries = try await toolbox.source.store.recordEntries()
        let records = Records(toolbox.activities, entries: entries).records.filter { sport == nil || $0.kind.sport == sport }
        func fact(_ best: Records.Best) -> Value {
            Facts.object([
                "value": Facts.number(best.value, digits: 1), "date": Facts.day(best.activity.localStart),
                "activity_id": .int(Int(best.activity.id)),
            ])
        }
        let facts: Value = [
            "records": .array(
                records.map { record in
                    Facts.object([
                        "sport": .string(record.kind.sport.rawValue), "record": .string(Facts.name(record.kind)),
                        "best": fact(record.best),
                        "by_year": .object(
                            Dictionary(uniqueKeysWithValues: record.byYear.map { ("\($0.key)", fact($0.value)) })),
                    ])
                })
        ]
        var view = ViewModel(title: words("Records", "Rekorlar"))
        view.rows = records.map { record in
            .init(
                title: words.name(record.kind),
                detail: "\(words.name(record.kind.sport)) · \(words.date(record.best.activity.localStart))",
                value: words.value(record.best.value, of: record.kind), color: Palette.color(record.kind.sport),
                call: .init(tool: "get_activity", arguments: ["id": "\(record.best.activity.id)"]))
        }
        return Answer(facts, view)
    }

    static let power = ToolSpec(
        name: "get_power_curve", title: "Power curve",
        description: """
            The best average power held for each duration from 1 second to 2 hours over a range of days, next to the range \
            of the same length before it. Shows where power was gained or lost.
            """,
        properties: [
            "sport": Schema.choice(Sport.self, "Default: ride."),
            "days": Schema.integer(7...3650, "Length of the range. Default: 90."),
            "until": Schema.day("Last day of the range. Default: today."),
        ]
    ) { toolbox, arguments in
        let words = toolbox.words
        let sport = try arguments.choice("sport", Sport.self) ?? .ride
        let days = try arguments.integer("days", default: 90, in: 7...3650)
        let end = Calendar.training.startOfDay(for: try arguments.day("until") ?? toolbox.now).addingTimeInterval(86_399)
        let length = Double(days) * 86_400
        let store = toolbox.source.store
        let current = try await store.powerBests(sport, durations: PowerCurve.durations, in: (end - length + 1)...end)
        let previous = try await store.powerBests(
            sport, durations: PowerCurve.durations, in: (end - 2 * length + 1)...(end - length))
        let facts = Facts.object([
            "sport": .string(sport.rawValue), "from": Facts.day(end - length + 1), "to": Facts.day(end),
            "best_power_w": Facts.power(current), "best_power_w_in_the_range_before": Facts.power(previous),
        ])
        guard !current.isEmpty else { return Answer(facts) }
        var view = ViewModel(title: words("Power curve", "Güç eğrisi"))
        view.controls = [90, 180, 365].map { choice in
            .init(
                label: words("\(choice) days", "\(choice) gün"), isSelected: choice == days,
                call: .init(tool: "get_power_curve", arguments: ["sport": sport.rawValue, "days": "\(choice)"]))
        }
        view.tiles = [5, 60, 300, 1200].compactMap { duration in
            current[duration].map { .init(label: words.length(duration), value: "\(words.number($0)) W") }
        }
        let durations = PowerCurve.durations.filter { current[$0] != nil || previous[$0] != nil }
        view.charts = [
            .init(
                kind: .lines, labels: durations.map(words.length),
                series: [
                    .init(
                        name: words("Last \(days) days", "Son \(days) gün"), color: Palette.violet,
                        values: durations.map { current[$0]?.rounded() }),
                    .init(
                        name: words("The \(days) days before", "Önceki \(days) gün"), color: Palette.grey,
                        values: durations.map { previous[$0]?.rounded() }),
                ], unit: "W")
        ]
        return Answer(facts, view)
    }

    private func find(_ id: Int64) throws -> Activity {
        guard let activity = activities.first(where: { $0.id == id }) else {
            throw Refusal("There is no activity \(id). Use list_activities to find the right id.")
        }
        return activity
    }

    private var missingRecording: String {
        "This Mac has no recording of this activity. If it was not entered by hand, opening it once in Kulvar downloads it."
    }

    func row(_ activity: Activity) -> ViewModel.Row {
        .init(
            title: activity.name, detail: "\(words.name(activity.sport)) · \(words.date(activity.localStart, "EEE d MMM yyyy"))",
            value: activity.distance > 0 && activity.sport != .strength
                ? words.value(activity.distance, of: .distance) : words.duration(activity.duration),
            color: Palette.color(activity.sport), call: .init(tool: "get_activity", arguments: ["id": "\(activity.id)"]))
    }

    private func view(of activity: Activity, _ track: Track?) -> ViewModel {
        var view = ViewModel(
            title: activity.name,
            figure: activity.distance > 0 ? words.value(activity.distance, of: .distance) : words.duration(activity.duration),
            sentence: "\(words.name(activity.sport)) · \(words.date(activity.localStart, "EEEE d MMMM yyyy"))")
        view.tiles = [.init(label: words("Time", "Süre"), value: Words.clock(activity.duration))]
        if activity.elevationGain > 0 {
            view.tiles.append(.init(label: words("Climb", "Tırmanış"), value: words.value(activity.elevationGain, of: .elevation)))
        }
        if let rate = activity.averageHeartRate {
            view.tiles.append(.init(label: words("Heart rate", "Nabız"), value: "\(words.number(rate)) bpm"))
        }
        if let power = activity.averagePower {
            view.tiles.append(.init(label: words("Power", "Güç"), value: "\(words.number(power)) W"))
        }
        guard let track else { return view }
        let profile = TrackProfile(track, maximumPoints: 240)
        if profile.hasRoute { view.route = Self.shape(of: profile.points) }
        // Metres that a pace is given for. Rides are about speed.
        let paceLength: Double? =
            switch activity.sport {
            case .run, .walk: 1000
            case .swim: 100
            default: nil
            }
        let labels = profile.points.map { point in
            profile.distance > 0 ? "\(words.number(point.distance / 1000, digits: 1)) km" : Words.clock(point.elapsed)
        }
        func chart(
            _ title: String, _ color: String, _ unit: String, zero: Bool, format: ViewModel.Chart.Format = .number,
            _ value: (TrackProfile.Point) -> Double?
        ) {
            let values = profile.points.map { value($0).map { ($0 * 10).rounded() / 10 } }
            guard values.count(where: { $0 != nil }) > 1 else { return }
            view.charts.append(
                .init(
                    title: title, kind: .lines, labels: labels, series: [.init(name: title, color: color, values: values)],
                    format: format, unit: unit, startsAtZero: zero))
        }
        chart(words("Elevation", "Yükselti"), Palette.grey, "m", zero: false) { $0.altitude }
        // Drawn as speed, so that faster is higher, and written as pace.
        if let paceLength {
            chart(words("Pace", "Tempo"), Palette.blue, paceLength == 1000 ? "/km" : "/100 m", zero: true, format: .pace) {
                // Pace lengths per 100,000 seconds: large enough to survive rounding to one decimal.
                $0.speed.map { $0 / paceLength * 100_000 }
            }
        } else {
            chart(words("Speed", "Hız"), Palette.blue, "km/h", zero: true) { $0.speed.map { $0 * 3.6 } }
        }
        chart(words("Heart rate", "Nabız"), Palette.red, "bpm", zero: false) { $0.heartRate }
        chart(words("Power", "Güç"), Palette.violet, "W", zero: true) { $0.power }
        return view
    }

    /// Fits the route in a square from 0 to 1. Only the shape is left: no position, size or direction of travel in it
    /// says where it was.
    static func shape(of points: [TrackProfile.Point]) -> [[Double]] {
        let known = points.filter { $0.latitude != nil && $0.longitude != nil }
        guard let middle = known.first?.latitude else { return [] }
        let xs = known.map { $0.longitude! * cos(middle * .pi / 180) }
        let ys = known.map { -$0.latitude! }
        let size = max(xs.max()! - xs.min()!, ys.max()! - ys.min()!, 1e-9)
        return zip(known, zip(xs, ys)).map { point, position in
            [
                ((position.0 - xs.min()!) / size * 1000).rounded() / 1000,
                ((position.1 - ys.min()!) / size * 1000).rounded() / 1000, Palette.gradientStep(point.gradient),
            ]
        }
    }
}

extension Facts {
    static func power(_ bests: [Int: Double]) -> Value {
        .object(Dictionary(uniqueKeysWithValues: bests.map { ("\($0.key)s", .int(Int($0.value.rounded()))) }))
    }

    static func lap(_ lap: Track.Lap, number index: Int, sport: Sport) -> Value {
        object([
            "lap": .int(index), "duration_s": number(lap.duration),
            "distance_km": lap.distance > 0 ? number(lap.distance / 1000, digits: 2) : nil,
            "speed_kmh": sport == .ride ? number(lap.speed.map { $0 * 3.6 }, digits: 1) : nil,
            "pace_per_km": sport == .run || sport == .walk ? lap.speed.map { .string(Words.clock(1000 / $0)) } : nil,
            "average_hr": number(lap.averageHeartRate), "average_power_w": number(lap.averagePower),
            "climb_m": number(lap.ascent),
        ])
    }
}
