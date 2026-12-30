import Foundation
import KulvarModel

/// Zwift's workout file, which TrainingPeaks takes as well. It knows bikes and runs, and nothing but shares of threshold.
public enum ZWO {
    public static func supports(_ workout: Workout) -> Bool {
        [.ride, .run].contains(workout.sport) && workout.allSteps.contains { $0.length != .open }
    }

    /// Nil for a sport the format does not know. Open steps last five minutes, because every step needs a length.
    public static func data(for workout: Workout, athlete: Athlete) -> Data? {
        guard supports(workout) else { return nil }
        var body = ""
        for block in workout.blocks {
            if block.repeats > 1, block.steps.count == 2,
                let on = steady(block.steps[0], workout, athlete), let off = steady(block.steps[1], workout, athlete)
            {
                body += "    <IntervalsT Repeat=\"\(block.repeats)\" OnDuration=\"\(on.seconds)\" OffDuration=\"\(off.seconds)\" "
                body += "OnPower=\"\(on.share)\" OffPower=\"\(off.share)\"/>\n"
                continue
            }
            for _ in 0..<block.repeats {
                for step in block.steps { body += "    " + element(step, workout, athlete) + "\n" }
            }
        }
        return Data(
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <workout_file>
              <author>Kulvar</author>
              <name>\(escape(workout.title))</name>
              <description>\(escape(workout.note))</description>
              <sportType>\(workout.sport == .run ? "run" : "bike")</sportType>
              <workout>
            \(body)  </workout>
            </workout_file>

            """.utf8)
    }

    private static func seconds(_ step: Workout.Step, _ workout: Workout, _ athlete: Athlete) -> Int {
        max(1, Int((workout.extent(of: step, athlete: athlete)?.duration ?? 300).rounded()))
    }

    /// A step held at one level, for the short form of repeats. Nil when it has a note or a range that would be lost.
    private static func steady(_ step: Workout.Step, _ workout: Workout, _ athlete: Athlete) -> (seconds: Int, share: String)? {
        guard step.note.isEmpty, [.work, .recovery, .rest].contains(step.kind) else { return nil }
        return (seconds(step, workout, athlete), number(middle(workout.intensity(of: step, athlete: athlete))))
    }

    private static func element(_ step: Workout.Step, _ workout: Workout, _ athlete: Athlete) -> String {
        let range = workout.intensity(of: step, athlete: athlete)
        let time = "Duration=\"\(seconds(step, workout, athlete))\""
        let (name, power): (String, String) =
            switch step.kind {
            case .warmUp: ("Warmup", "PowerLow=\"\(number(range.lowerBound))\" PowerHigh=\"\(number(range.upperBound))\"")
            // Zwift reads the first number as where the cool-down begins.
            case .coolDown: ("Cooldown", "PowerLow=\"\(number(range.upperBound))\" PowerHigh=\"\(number(range.lowerBound))\"")
            default: ("SteadyState", "Power=\"\(number(middle(range)))\"")
            }
        guard !step.note.isEmpty else { return "<\(name) \(time) \(power)/>" }
        return "<\(name) \(time) \(power)><textevent timeoffset=\"0\" message=\"\(escape(step.note))\"/></\(name)>"
    }

    private static func middle(_ range: ClosedRange<Double>) -> Double { (range.lowerBound + range.upperBound) / 2 }

    /// Always with a point, whatever the language of the device.
    private static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...3)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    static func escape(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
            .replacing("\"", with: "&quot;")
    }
}
