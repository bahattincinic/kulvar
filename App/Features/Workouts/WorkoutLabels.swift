import KulvarModel
import KulvarStats
import KulvarWorkouts
import SwiftUI

extension Muscle {
    var title: LocalizedStringResource {
        switch self {
        case .quads: "Front thighs"
        case .hamstrings: "Back thighs"
        case .glutes: "Glutes"
        case .calves: "Calves"
        case .chest: "Chest"
        case .back: "Back"
        case .shoulders: "Shoulders"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs: "Core"
        }
    }
}

extension Equipment {
    var title: LocalizedStringResource {
        switch self {
        case .body: "Body weight"
        case .dumbbell: "Dumbbell"
        case .barbell: "Barbell"
        case .kettlebell: "Kettlebell"
        case .cable: "Cable"
        case .band: "Band"
        case .machine: "Machine"
        case .other: "Other"
        }
    }

    /// Whether a weight in kilograms means something.
    var hasWeight: Bool { ![.body, .band].contains(self) }
    var weightStep: Double { self == .barbell || self == .machine || self == .cable ? 2.5 : 1 }
}

extension Drill.Stroke {
    var title: LocalizedStringResource {
        switch self {
        case .freestyle: "Freestyle"
        case .backstroke: "Backstroke"
        case .breaststroke: "Breaststroke"
        case .butterfly: "Butterfly"
        case .any: "Turns and basics"
        }
    }
}

extension Drill.Focus {
    var title: LocalizedStringResource {
        switch self {
        case .body: "Body position"
        case .kick: "Kick"
        case .catching: "Catch and pull"
        case .recovery: "Recovery"
        case .rotation: "Rotation"
        case .timing: "Timing"
        case .breathing: "Breathing"
        case .openWater: "Open water"
        case .turns: "Turns"
        }
    }
}

extension Drill.Equipment {
    var title: LocalizedStringResource {
        switch self {
        case .board: "Kickboard"
        case .buoy: "Pull buoy"
        case .fins: "Fins"
        case .snorkel: "Snorkel"
        }
    }
}

extension Drill {
    var levelTitle: LocalizedStringResource {
        switch level {
        case 1: "Beginner"
        case 2: "Intermediate"
        default: "Advanced"
        }
    }
}

extension Workout.Kind {
    var title: LocalizedStringResource {
        switch self {
        case .warmUp: "Warm-up"
        case .work: "Work"
        case .recovery: "Easy"
        case .rest: "Rest"
        case .coolDown: "Cool-down"
        }
    }

    var color: Color {
        switch self {
        case .warmUp: Color(light: 0xE0A030, dark: 0xE8B04A)
        case .work: Theme.brand
        case .recovery: Theme.good
        case .rest: Theme.secondary
        case .coolDown: Theme.speed
        }
    }
}

/// The libraries carry their own texts in both languages.
private let readsTurkish = Bundle.main.preferredLocalizations.first?.hasPrefix("tr") == true

extension Drill.Words { var local: String { text(turkish: readsTurkish) } }
extension Drill.Lists { var local: [String] { text(turkish: readsTurkish) } }

extension Workout {
    static let sports: [Sport] = [.strength, .swim, .ride, .run]

    var symbol: String { route == nil ? sport.symbol : "map" }

    /// Kulvar goes along with what is done beside a phone. A watch leads the rest.
    var canPlay: Bool { sport == .strength && !exercises.isEmpty || sport == .swim && !blocks.isEmpty }

    func summary(for athlete: Athlete) -> String {
        if let route { return Format.kilometres(route.length) }
        if sport == .strength {
            return "\(String(localized: "\(exercises.count) exercises")) · \(String(localized: "\(exercises.reduce(0) { $0 + $1.sets }) sets"))"
        }
        let duration = Format.hours(duration(for: athlete)), distance = distance(for: athlete)
        guard distance > 0, sport != .ride else { return duration }
        return "\(sport == .swim ? Format.metres(distance) : Format.kilometres(distance)) · \(String(localized: "about \(duration)"))"
    }
}

extension Workout.Length {
    func text(_ sport: Sport) -> String {
        switch self {
        case .time(let seconds): Self.time(seconds)
        case .distance(let metres): sport == .swim || metres < 1000 ? Format.metres(metres) : Format.kilometres(metres)
        case .open: String(localized: "Until you press lap")
        }
    }

    static func time(_ seconds: Double) -> String {
        seconds < 60
            ? String(localized: "\(Int(seconds)) s")
            : seconds.truncatingRemainder(dividingBy: 60) == 0
                ? String(localized: "\(Int(seconds / 60)) min") : Format.clock(seconds)
    }
}

extension Workout.Target {
    func text(_ sport: Sport, athlete: Athlete) -> String? {
        func pair(_ low: String, _ high: String) -> String { low == high ? low : "\(low)–\(high)" }
        switch self {
        case .none: return nil
        case .power(let low, let high):
            let shares = Format.portion(low) == Format.portion(high) ? Format.portion(high) : "\(Format.whole(low * 100))–\(Format.portion(high))"
            guard let ftp = athlete.ftp else { return shares }
            return "\(pair(Format.whole(low * ftp), Format.whole(high * ftp))) W · \(shares)"
        case .heartRate(let low, let high): return "\(pair(Format.whole(low), Format.whole(high))) bpm"
        case .speed(let low, let high):
            guard let slow = Format.effortValue(low, sport: sport), let fast = Format.effortValue(high, sport: sport) else { return nil }
            // A pace reads from fast to slow, a speed from slow to fast.
            return "\(sport == .ride ? pair(slow, fast) : pair(fast, slow)) \(Format.effortUnit(sport))"
        }
    }
}

extension Workout.Amount {
    var text: String {
        switch self {
        case .repetitions(let count): String(localized: "\(count) reps")
        case .seconds(let seconds): Workout.Length.time(seconds)
        }
    }
}

extension Format {
    static func weight(_ kilograms: Double) -> String { "\(kilograms.formatted(.number.precision(.fractionLength(0...2)))) kg" }
}
