import Foundation
import KulvarModel

/// Reads days, nights and weights out of Polar's answers.
enum PolarDays {
    /// Steps by day. Polar counts them minute by minute and for each device, and the one that counted most was worn.
    static func steps(_ data: Data) throws -> [Date: Double] {
        struct Answer: Decodable {
            struct Activities: Decodable { var activityDays: [Day]? }
            struct Day: Decodable {
                var date: String
                var activitiesPerDevice: [Device]?
            }
            struct Device: Decodable { var activitySamples: [Samples]? }
            struct Samples: Decodable { var stepSamples: Steps? }
            struct Steps: Decodable { var steps: [Double]? }
            var activities: Activities?
        }
        var steps: [Date: Double] = [:]
        for item in try decode(Answer.self, data).activities?.activityDays ?? [] {
            guard let day = Calendar.trainingDay(item.date) else { continue }
            let counts = (item.activitiesPerDevice ?? []).map { device in
                (device.activitySamples ?? []).reduce(0) { $0 + ($1.stepSamples?.steps ?? []).reduce(0, +) }
            }
            if let most = counts.max(), most > 0 { steps[day] = max(most, steps[day] ?? 0) }
        }
        return steps
    }

    static func daysWithActivity(_ data: Data) throws -> [Date] {
        struct Answer: Decodable {
            struct Activities: Decodable { var activityDays: [Day]? }
            struct Day: Decodable { var date: String }
            var activities: Activities?
        }
        return try decode(Answer.self, data).activities?.activityDays?.compactMap { Calendar.trainingDay($0.date) } ?? []
    }

    /// Nights by the day they end on. Without details only the days are filled in.
    static func nights(_ data: Data) throws -> [DailyHealth] {
        struct Answer: Decodable {
            struct Night: Decodable {
                var sleepDate: String
                var sleepEvaluation: Evaluation?
            }
            struct Evaluation: Decodable {
                var asleepDuration: String?
                var phaseDurations: Phases?
            }
            struct Phases: Decodable { var rem, light, deep: String? }
            var nightSleeps: [Night]?
        }
        return try decode(Answer.self, data).nightSleeps?.compactMap { night in
            guard let day = Calendar.trainingDay(night.sleepDate) else { return nil }
            let (evaluation, phases) = (night.sleepEvaluation, night.sleepEvaluation?.phaseDurations)
            return DailyHealth(
                day: day, sleep: seconds(evaluation?.asleepDuration).flatMap { $0 > 0 ? $0 : nil }, deepSleep: seconds(phases?.deep),
                lightSleep: seconds(phases?.light), remSleep: seconds(phases?.rem))
        } ?? []
    }

    static func variability(_ data: Data) throws -> [Date: Double] {
        struct Answer: Decodable {
            struct Results: Decodable { var nightlyRechargeResults: [Night]? }
            struct Night: Decodable {
                var sleepResultDate: String?
                var meanNightlyRecoveryRmssd: Double?
            }
            var nightlyRechargeResults: Results?
        }
        var values: [Date: Double] = [:]
        for night in try decode(Answer.self, data).nightlyRechargeResults?.nightlyRechargeResults ?? [] {
            guard let day = night.sleepResultDate.flatMap({ Calendar.trainingDay($0) }), let value = night.meanNightlyRecoveryRmssd,
                value > 0
            else { continue }
            values[day] = value
        }
        return values
    }

    /// Weights are entries of Polar's calendar. The newest of a day counts.
    static func weights(_ data: Data) throws -> [BodyWeight] {
        struct Answer: Decodable {
            struct Contents: Decodable { var entries: [Entry]? }
            struct Entry: Decodable { var weight: Weight? }
            struct Weight: Decodable {
                var dateTime: String?
                var value: Double?
            }
            var data: Contents?
        }
        var newest: [Date: (time: String, weight: BodyWeight)] = [:]
        for case let weight? in try decode(Answer.self, data).data?.entries?.map(\.weight) ?? [] {
            guard let time = weight.dateTime, let day = Calendar.trainingDay(time), let value = weight.value, value > 0,
                time >= newest[day]?.time ?? ""
            else { continue }
            newest[day] = (time, BodyWeight(day: day, kilograms: value))
        }
        return newest.values.map(\.weight).sorted { $0.day < $1.day }
    }

    /// "27000s", or "27000.5s".
    private static func seconds(_ text: String?) -> Double? { text.flatMap { $0.last == "s" ? Double($0.dropLast()) : nil } }

    private static func decode<Value: Decodable>(_ type: Value.Type, _ data: Data) throws -> Value {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw PolarError.unexpectedResponse }
    }
}
