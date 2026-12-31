import Foundation
import KulvarModel

/// Puts together days from Garmin's separate answers.
struct GarminDays {
    private var days: [Date: DailyHealth] = [:]

    var all: [DailyHealth] { days.values.filter { !$0.isEmpty }.sorted { $0.day < $1.day } }

    private mutating func change(_ day: String?, _ edit: (inout DailyHealth) -> Void) {
        guard let day = day.flatMap({ Calendar.trainingDay($0) }) else { return }
        edit(&days[day, default: DailyHealth(day: day)])
    }

    mutating func addSummaries(_ data: Data) throws {
        struct Answer: Decodable {
            struct Day: Decodable {
                struct Movement: Decodable { var steps: Double? }
                struct HeartRate: Decodable { var restingValue: Double? }
                var calendarDate: String?
                var movement: Movement?
                var heartRate: HeartRate?
            }
            var data: [Day]?
        }
        for item in try Self.decode(Answer.self, data).data ?? [] {
            change(item.calendarDate) {
                // A day the watch stayed in the drawer has no steps, which is not the same as having taken none.
                $0.steps = Self.positive(item.movement?.steps)
                $0.restingHeartRate = Self.positive(item.heartRate?.restingValue)
            }
        }
    }

    /// Garmin also lists the nights it knows nothing of, with everything empty.
    mutating func addSleep(_ data: Data) throws {
        struct Night: Decodable {
            var calendarDate: String?
            var sleepTimeSeconds: Double?
            var deepSleepSeconds: Double?
            var lightSleepSeconds: Double?
            var remSleepSeconds: Double?
        }
        for night in try Self.decode([Night].self, data) {
            guard let seconds = Self.positive(night.sleepTimeSeconds) else { continue }
            change(night.calendarDate) {
                $0.sleep = seconds
                $0.deepSleep = night.deepSleepSeconds
                $0.lightSleep = night.lightSleepSeconds
                $0.remSleep = night.remSleepSeconds
            }
        }
    }

    mutating func addVariability(_ data: Data) throws {
        struct Answer: Decodable {
            struct Night: Decodable {
                var calendarDate: String?
                var lastNightAvg: Double?
            }
            var hrvSummaries: [Night]?
        }
        for night in try Self.decode(Answer?.self, data)?.hrvSummaries ?? [] {
            guard let value = Self.positive(night.lastNightAvg) else { continue }
            change(night.calendarDate) { $0.variability = value }
        }
    }

    static func weights(_ data: Data) throws -> [BodyWeight] {
        struct Answer: Decodable {
            struct Day: Decodable {
                struct Weight: Decodable {
                    var calendarDate: String?
                    /// Grams.
                    var weight: Double?
                }
                var summaryDate: String?
                var latestWeight: Weight?
            }
            var dailyWeightSummaries: [Day]?
        }
        return try decode(Answer?.self, data)?.dailyWeightSummaries?.compactMap { item in
            guard let day = (item.summaryDate ?? item.latestWeight?.calendarDate).flatMap({ Calendar.trainingDay($0) }),
                let grams = positive(item.latestWeight?.weight)
            else { return nil }
            return BodyWeight(day: day, kilograms: grams / 1000)
        } ?? []
    }

    private static func positive(_ value: Double?) -> Double? { value.flatMap { $0 > 0 ? $0 : nil } }

    private static func decode<Value: Decodable>(_ type: Value.Type, _ data: Data) throws -> Value {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw GarminError.unexpectedResponse }
    }
}
