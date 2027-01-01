import Foundation
import KulvarModel

/// A race or another day to train for.
public struct Race: Identifiable, Hashable, Codable, Sendable {
    /// In the order they are offered, sport by sport. The names are saved, so they must not change.
    public enum Kind: String, CaseIterable, Identifiable, Codable, Sendable {
        case fiveK, tenK, halfMarathon, marathon, ultra, trailRun, otherRun
        case roadRace, granFondo, timeTrial, gravel, mountainBike, otherRide
        case sprintTriathlon, olympicTriathlon, halfTriathlon, fullTriathlon, duathlon, aquathlon, otherMultisport
        case openWater, poolSwim
        case other

        public var id: String { rawValue }

        public var sport: Sport {
            switch self {
            case .fiveK, .tenK, .halfMarathon, .marathon, .ultra, .trailRun, .otherRun: .run
            case .roadRace, .granFondo, .timeTrial, .gravel, .mountainBike, .otherRide: .ride
            case .sprintTriathlon, .olympicTriathlon, .halfTriathlon, .fullTriathlon, .duathlon, .aquathlon,
                .otherMultisport:
                .multisport
            case .openWater, .poolSwim: .swim
            case .other: .other
            }
        }
    }

    /// Something to arrange before the race.
    public struct Task: Identifiable, Hashable, Codable, Sendable {
        public var id: UUID
        public var title: String
        public var isDone: Bool
        /// The day to be reminded of it, in the `localStart` convention.
        public var reminder: Date?

        public init(id: UUID = UUID(), title: String, isDone: Bool = false, reminder: Date? = nil) {
            self.id = id
            self.title = title
            self.isDone = isDone
            self.reminder = reminder.map { Calendar.training.startOfDay(for: $0) }
        }
    }

    /// Which activity is the recording of the race.
    public enum Recording: Hashable, Codable, Sendable {
        /// The one that fits the day and the sport.
        case automatic
        case none
        case activity(Int64)
    }

    public var id: UUID
    public var title: String
    /// The start of the day, in the `localStart` convention.
    public private(set) var day: Date
    public var kind: Kind
    public var note: String
    /// What the person wants from the day, in their own words.
    public var goals: [String]
    public var place: String
    public var tasks: [Task]
    /// Whether to say so a week and a day before.
    public var isAnnounced: Bool
    public var recording: Recording
    /// When the chosen recording began. Its number changes with the source, its start does not.
    public var recordingStart: Date?

    public init(
        id: UUID = UUID(), title: String, on date: Date, kind: Kind, note: String = "", goals: [String] = [],
        place: String = "", tasks: [Task] = [], isAnnounced: Bool = false,
        recording: Recording = .automatic, recordingStart: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.note = note
        self.goals = goals
        self.place = place
        self.tasks = tasks
        self.isAnnounced = isAnnounced
        self.recording = recording
        self.recordingStart = recordingStart
        day = Calendar.training.startOfDay(for: date)
    }

    /// Races saved before 0.7 have no place, tasks or announcement, and before 0.9.1 no recording. They must still open.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        day = try values.decode(Date.self, forKey: .day)
        kind = try values.decode(Kind.self, forKey: .kind)
        note = try values.decode(String.self, forKey: .note)
        goals = try values.decode([String].self, forKey: .goals)
        place = try values.decodeIfPresent(String.self, forKey: .place) ?? ""
        tasks = try values.decodeIfPresent([Task].self, forKey: .tasks) ?? []
        isAnnounced = try values.decodeIfPresent(Bool.self, forKey: .isAnnounced) ?? false
        recording = try values.decodeIfPresent(Recording.self, forKey: .recording) ?? .automatic
        recordingStart = try values.decodeIfPresent(Date.self, forKey: .recordingStart)
    }

    public var sport: Sport { kind.sport }

    /// The race with its recording under the number it has elsewhere, when both mean the same one. Two devices with
    /// different sources would otherwise take turns in renumbering it.
    public func numbered(like other: Race) -> Race {
        guard case .activity = recording, case .activity = other.recording, let start = recordingStart,
            let otherStart = other.recordingStart, Journal.isSameStart(start, otherStart)
        else { return self }
        var race = self
        (race.recording, race.recordingStart) = (other.recording, otherStart)
        return race
    }

    /// Zero on the day itself, negative afterwards.
    public func daysLeft(now: Date) -> Int {
        Calendar.training.dateComponents([.day], from: Calendar.training.startOfDay(for: now), to: day).day ?? 0
    }

    /// The recording of the race: the chosen one, or else the longest activity in its sport that day. Other events take
    /// any sport. A chosen one that is gone, because the source changed, is looked for by its day again.
    public func result(in activities: [Activity]) -> Activity? {
        switch recording {
        case .none: return nil
        case .activity(let id): if let chosen = activities.first(where: { $0.id == id }) { return chosen }
        case .automatic: break
        }
        return activities.filter(fits).max { $0.duration < $1.duration }
    }

    private func fits(_ activity: Activity) -> Bool {
        (activity.sport == sport || kind == .other) && activity.localStart >= day
            && activity.localStart < day.addingTimeInterval(86_400)
    }

    /// Whether the activity is this race's recording. Cheap for the many that are not.
    public func isRecorded(by activity: Activity, among activities: [Activity]) -> Bool {
        if recording == .activity(activity.id) { return true }
        return recording != .none && fits(activity) && result(in: activities)?.id == activity.id
    }
}

/// The training in a race's sport over four weeks.
public struct BuildUp: Equatable, Sendable {
    public var totals: Totals
    public var longest: Activity
    /// What the weeks are measured in: distance, or time where the sports differ.
    public var metric: Metric

    public var perWeek: Double { totals[metric] / 4 }
}

extension Race {
    /// The last four weeks, or the four before the race once it is over. A triathlon counts every sport.
    public func buildUp(_ activities: [Activity], now: Date) -> BuildUp? {
        let countsAll = sport == .multisport || sport == .other
        let end = daysLeft(now: now) < 0 ? day : now
        let recent = activities.filter {
            (countsAll || $0.sport == sport) && $0.localStart > end.addingTimeInterval(-28 * 86_400) && $0.localStart <= end
        }
        let longest = recent.max { countsAll ? $0.duration < $1.duration : $0.distance < $1.distance }
        return longest.map { BuildUp(totals: Totals(recent), longest: $0, metric: countsAll ? .duration : .distance) }
    }
}

extension [Race] {
    /// Gives a chosen recording that is gone to the activity that began at the same time, and notes the start of those
    /// chosen before it was kept. Returns the races that changed.
    public mutating func follow(_ activities: [Activity]) -> Set<Race.ID> {
        var changed: Set<Race.ID> = []
        for index in indices {
            guard case .activity(let id) = self[index].recording else { continue }
            let found: Activity?
            if let same = activities.first(where: { $0.id == id }) {
                found = same
            } else {
                found = self[index].recordingStart.flatMap { start in
                    activities.filter { Journal.isSameStart($0.start, start) }.min {
                        abs($0.start.timeIntervalSince(start)) < abs($1.start.timeIntervalSince(start))
                    }
                }
            }
            guard let found, found.id != id || found.start != self[index].recordingStart else { continue }
            self[index].recording = .activity(found.id)
            self[index].recordingStart = found.start
            changed.insert(self[index].id)
        }
        return changed
    }

    /// Today's and later, the nearest first.
    public func upcoming(now: Date) -> [Race] { filter { $0.daysLeft(now: now) >= 0 }.sorted { $0.day < $1.day } }

    /// The latest first.
    public func past(now: Date) -> [Race] { filter { $0.daysLeft(now: now) < 0 }.sorted { $0.day > $1.day } }
}

/// A task still to do, with the race it is for.
public struct OpenTask: Equatable, Identifiable, Sendable {
    public var race: Race
    public var task: Race.Task

    public var id: UUID { task.id }
    /// The day to do it by: the one to be reminded on, or else the race itself.
    public var due: Date { task.reminder ?? race.day }

    /// Its day has come, and it is still open.
    public func isDue(now: Date) -> Bool { !task.isDone && due <= now }
}

extension [Race] {
    /// What is left to arrange for the races ahead, the most urgent first. Tasks in `keeping` are listed even when they
    /// are done, so that a line does not vanish under the finger that ticked it.
    public func openTasks(now: Date, keeping: Set<UUID> = []) -> [OpenTask] {
        upcoming(now: now)
            .flatMap { race in race.tasks.map { OpenTask(race: race, task: $0) } }
            .filter { !$0.task.isDone || keeping.contains($0.id) }
            .enumerated().sorted { ($0.element.due, $0.offset) < ($1.element.due, $1.offset) }.map(\.element)
    }
}

/// One notification about a race, on the morning of its day.
public struct RaceReminder: Equatable, Sendable {
    public enum Subject: Equatable, Sendable {
        case task(Race.Task)
        case race
    }

    public static let hour = 9

    public var race: Race
    public var day: Date
    public var subject: Subject

    /// Stays the same as long as the reminder is the same one.
    public var id: String {
        switch subject {
        case .task(let task): task.id.uuidString
        case .race: "\(race.id.uuidString)-\(race.daysLeft(now: day))"
        }
    }

    public var daysLeft: Int { race.daysLeft(now: day) }
}

extension [Race] {
    /// Everything still to be reminded of, the soonest first. What is done or over is left out.
    public func reminders(now: Date) -> [RaceReminder] {
        upcoming(now: now).flatMap { race in
            let tasks = race.tasks.compactMap { task in
                task.isDone ? nil : task.reminder.map { RaceReminder(race: race, day: $0, subject: .task(task)) }
            }
            let race =
                race.isAnnounced
                ? [7, 1].map { RaceReminder(race: race, day: race.day.addingTimeInterval(-Double($0) * 86_400), subject: .race) } : []
            return tasks + race
        }
        .filter { $0.day.addingTimeInterval(Double(RaceReminder.hour) * 3600) > now }
        .sorted { $0.day < $1.day }
    }
}

extension Race {
    /// A race to go with an activity that turned out to be one.
    public init(for activity: Activity) {
        self.init(
            title: activity.name, on: activity.localStart, kind: Kind(for: activity), place: activity.locationName ?? "",
            recording: .activity(activity.id))
    }
}

extension Race.Kind {
    /// The usual race over an activity's distance. Watches measure a little more than the course.
    public init(for activity: Activity) {
        let kilometres = activity.distance / 1000
        switch activity.sport {
        case .run:
            switch kilometres {
            case 4.8...5.4: self = .fiveK
            case 9.7...10.6: self = .tenK
            case 20.6...22: self = .halfMarathon
            case 41.5...43.5: self = .marathon
            case 43.5...: self = .ultra
            default: self = activity.typeKey.contains("trail") ? .trailRun : .otherRun
            }
        case .ride:
            self = activity.typeKey.contains("gravel") ? .gravel : activity.typeKey.contains("mountain") ? .mountainBike : .otherRide
        case .swim: self = activity.typeKey.contains("open_water") ? .openWater : .poolSwim
        case .multisport: self = .otherMultisport
        default: self = .other
        }
    }
}
