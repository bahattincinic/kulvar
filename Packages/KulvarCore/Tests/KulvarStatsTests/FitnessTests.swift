import Foundation
import KulvarModel
import KulvarStats
import Testing

private let day = 86_400.0
private let start = Date(timeIntervalSince1970: 1_767_225_600)  // Thursday 2026-01-01

private func session(
    _ id: Int64, day number: Double, type: String = "running", hours: Double = 1, load: Double? = nil, zones: [Double] = [],
    distance: Double = 0, climb: Double = 0
) -> Activity {
    let date = start + number * day + 3600
    return Activity(
        id: id, name: "", typeKey: type, start: date, localStart: date, duration: hours * 3600, distance: distance,
        elevationGain: climb, trainingLoad: load, heartRateZoneSeconds: zones)
}

@Suite struct TrainingLoadTests {
    @Test func estimatesOnTheScaleOfTheKnownOnes() {
        let load = TrainingLoad([
            session(1, day: 0, load: 100, zones: [0, 3000, 0, 0, 0]),  // 100 zone minutes, so 1 each
            session(2, day: 1, zones: [0, 0, 3000, 0, 0]), session(3, day: 2, hours: 0.5),
        ])
        #expect(load.values == [1: 100, 2: 150, 3: 50])
        #expect(load.estimated == [2, 3])
    }

    @Test func worksWithNoLoadFromGarminAtAll() {
        let load = TrainingLoad([session(1, day: 0), session(2, day: 0, zones: [3600, 0, 0, 0, 0])])
        #expect(load.values == [1: 50, 2: 36])
    }
}

@Suite struct FitnessTests {
    private func days(_ activities: [Activity], until last: Double) -> [Fitness.Day] {
        Fitness.days(activities, load: TrainingLoad(activities), now: start + last * day + 7200)
    }

    @Test func aSteadyRoutineSettlesWithFormNearZero() throws {
        let last = try #require(days((0..<300).map { session(Int64($0), day: Double($0), load: 80) }, until: 299).last)
        #expect(abs(last.fitness - 80) < 0.1 && abs(last.fatigue - 80) < 0.1 && abs(last.form) < 0.1)
        #expect(Fitness.state(last) == .steady)
    }

    @Test func restBringsFormUpAndFitnessSlowlyDown() throws {
        let activities = (0..<100).map { session(Int64($0), day: Double($0), load: 80) }
        let days = days(activities, until: 106)
        #expect(days.count == 107)
        #expect(days[106].form > days[99].form)
        #expect(days[106].fitness < days[99].fitness && days[106].fitness > days[106].fatigue)
        #expect(Fitness.state(days[104]) == .fresh || Fitness.state(days[104]) == .detraining)
    }

    @Test func aHardWeekShowsAsBuildingOrMore() throws {
        var activities = (0..<100).map { session(Int64($0), day: Double($0), load: 60) }
        activities += (100..<107).map { session(Int64($0), day: Double($0), load: 150) }
        #expect(Fitness.state(try #require(days(activities, until: 107).last)) == .overreaching)
        #expect(days([], until: 5).isEmpty)
    }
}

@Suite struct GoalTests {
    @Test func comparesWithAnEvenPace() {
        let goal = Goal(granularity: .year, metric: .distance, sport: .run, target: 365_000)
        let activities = [
            session(1, day: 0, distance: 30_000), session(2, day: 5, distance: 20_000),
            session(3, day: 5, type: "cycling", distance: 90_000), session(4, day: -3, distance: 9_000),
        ]
        let progress = GoalProgress(goal, activities: activities, now: start + 40 * day)
        #expect(progress.done == 50_000)
        #expect(abs(progress.expected - 40_000) < 1e-6 && abs(progress.lead - 10_000) < 1e-6)
        #expect(progress.remaining == 315_000 && !progress.isReached)
    }

    @Test func aGoalSurvivesStorage() throws {
        let goal = Goal(granularity: .week, metric: .duration, target: 28_800)
        #expect(try JSONDecoder().decode(Goal.self, from: JSONEncoder().encode(goal)) == goal)
    }
}

@Suite struct RecordsTests {
    private let fiveK = RecordKind(.run, .time(over: 5000))

    @Test func keepsTheBestEverAndOfEachYear() throws {
        let activities = [
            session(1, day: -200, distance: 12_000), session(2, day: 3, distance: 8_000), session(3, day: 9, distance: 9_000),
        ]
        let records = Records(
            activities,
            entries: [
                .init(kind: fiveK, activityID: 1, value: 1300), .init(kind: fiveK, activityID: 2, value: 1250),
                .init(kind: fiveK, activityID: 3, value: 600),  // no one runs this fast
                .init(kind: fiveK, activityID: 99, value: 1000),  // deleted since
            ]
        ).records
        let record = try #require(records.first { $0.kind == fiveK })
        #expect(record.best.activity.id == 2)
        #expect(record.byYear.mapValues(\.value) == [2025: 1300, 2026: 1250])
        let longest = try #require(records.first { $0.kind == RecordKind(.run, .distance) })
        #expect(longest.best.activity.id == 1 && longest.byYear[2026]?.value == 9_000)
        #expect(!records.contains { $0.kind.sport == .ride })
    }
}
