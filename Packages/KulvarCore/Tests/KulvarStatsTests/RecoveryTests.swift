import Foundation
import KulvarModel
import Testing

@testable import KulvarStats

private let now = Date(timeIntervalSince1970: 1_790_000_000)
private let today = Calendar.training.startOfDay(for: now)
private func day(_ ago: Int) -> Date { today.addingTimeInterval(-Double(ago) * 86_400) }

@Suite struct RecoveryTests {
    private func night(_ ago: Int, _ hours: Double) -> DailyHealth { DailyHealth(day: day(ago), sleep: hours * 3600) }

    @Test func aNightIsComparedWithTheFourWeeksBefore() throws {
        // 7 and 8 hours in turn: 7.5 on average.
        let usual = (1...28).map { night($0, $0.isMultiple(of: 2) ? 7 : 8) }
        let short = try #require(Recovery(usual + [night(0, 5)], now: now).latest(.sleep))
        #expect(short.day == today)
        #expect(short.usual == 7.5 * 3600)
        #expect(short.standing == .below)
        #expect(Recovery(usual + [night(0, 7.6)], now: now).latest(.sleep)?.standing == .usual)
        #expect(Recovery(usual + [night(0, 9)], now: now).latest(.sleep)?.standing == .above)
        // Older nights do not count.
        #expect(Recovery(usual + [night(0, 5), night(40, 1)], now: now).latest(.sleep)?.usual == 7.5 * 3600)
    }

    @Test func aFewDaysAreNotUsual() throws {
        let reading = try #require(Recovery((0...6).map { night($0, 7) }, now: now).latest(.sleep))
        #expect(reading.usual == nil && reading.standing == nil)
        #expect(Recovery([night(4, 7)], now: now).latest(.sleep) == nil, "too old to be shown as the latest")
        #expect(Recovery([], now: now).measures.isEmpty)
    }

    @Test func stepsOfTodayAreNotOver() {
        let days = [DailyHealth(day: today, steps: 300), DailyHealth(day: day(1), steps: 9000)]
        #expect(Recovery(days, now: now).latest(.steps)?.value == 9000)
    }

    @Test func onlyWhatIsMeasuredIsListed() {
        let days = (0..<20).map { DailyHealth(day: day($0), restingHeartRate: 50, steps: 8000) } + [night(100, 7)]
        #expect(Recovery(days, now: now).measures == [.restingHeartRate, .steps])
    }

    @Test func aTrendNeedsThreeDaysOfAWeek() {
        let trend = Recovery([night(0, 6), night(1, 7), night(2, 8), night(20, 5)], now: now).trend(.sleep, last: 30)
        #expect(trend.map(\.day) == [day(0)])
        #expect(trend.first?.value == 25_200.0)
    }

    private func load(before: Double, now: Double) -> [Fitness.Day] {
        (0..<60).map { Fitness.Day(date: day(59 - $0), load: $0 >= 53 ? now : before, fitness: 0, fatigue: 0, form: 0) }
    }

    @Test func loadAndRestAreReadTogether() {
        let short = (0..<35).map { night($0, $0 < 7 ? 6.4 : 7.5) }
        let steady = (0..<35).map { night($0, 7.5) }
        let more = Recovery(short, now: now).finding(load: load(before: 50, now: 70))
        guard case .loadUpRestDown(let change, let signs) = more else { return #expect(Bool(false), "\(String(describing: more))") }
        #expect(abs(change - 0.4) < 0.001 && signs == [.sleep])
        #expect(Recovery(short, now: now).finding(load: load(before: 50, now: 50)) == .restDown(signs: [.sleep]))
        #expect(Recovery(steady, now: now).finding(load: load(before: 50, now: 50)) == .steady)
        guard case .loadUpRestSteady = Recovery(steady, now: now).finding(load: load(before: 50, now: 70)) else {
            return #expect(Bool(false))
        }
        let steps = (0..<35).map { DailyHealth(day: day($0), steps: 9000) }
        #expect(Recovery(steps, now: now).finding(load: load(before: 50, now: 70)) == nil, "steps say nothing about rest")
    }
}

@Suite struct WeightTrendTests {
    private func weight(_ ago: Int, _ kilograms: Double) -> BodyWeight { BodyWeight(day: day(ago), kilograms: kilograms) }

    @Test func aWeekEvensOutADay() {
        let trend = WeightTrend([weight(0, 74), weight(3, 76), weight(6, 75), weight(8, 90)])
        #expect(trend.latest?.kilograms == 74)
        #expect(trend.current == 75)
    }

    @Test func theFirstListWinsAndSlipsAreLeftOut() {
        let trend = WeightTrend([weight(1, 70)], [weight(1, 71), weight(2, 72), weight(3, 7.2)])
        #expect(trend.weights.map(\.kilograms) == [72, 70])
    }

    @Test func paceAndArrivalFollowTheLine() throws {
        // Half a kilogram a week, from 78 down to 76.
        let trend = WeightTrend((0...28).map { weight($0, 76 + Double($0) / 14) })
        #expect(abs(try #require(trend.pace(now: now)) + 0.5) < 0.0001)
        let goal = WeightGoal(start: 78, startDay: day(28), target: 74, by: day(-28))
        let progress = try #require(trend.progress(goal, now: now))
        #expect(abs(progress.left - 2.214) < 0.01)
        #expect(abs(try #require(progress.expected) - 0.5) < 0.02)
        let weeks = try #require(progress.arrival).timeIntervalSince(today) / (7 * 86_400)
        #expect(abs(weeks - 4.43) < 0.2)
        #expect(!progress.isReached)
        // The other way round there is no telling when.
        #expect(trend.progress(WeightGoal(start: 76, startDay: day(28), target: 80), now: now)?.arrival == nil)
    }

    @Test func tooFewWeightsHaveNoPace() {
        #expect(WeightTrend([weight(0, 75), weight(1, 76), weight(2, 75), weight(3, 76)]).pace(now: now) == nil)
        #expect(WeightTrend([weight(0, 75), weight(20, 76)]).pace(now: now) == nil)
    }

    @Test func aTargetIsReachedFromEitherSide() {
        #expect(WeightTrend([weight(0, 73.9)]).progress(WeightGoal(start: 78, startDay: day(50), target: 74), now: now)?.isReached == true)
        #expect(WeightTrend([weight(0, 64.2)]).progress(WeightGoal(start: 60, startDay: day(50), target: 64), now: now)?.share == 1)
        #expect(WeightTrend([]).progress(WeightGoal(start: 60, startDay: day(50), target: 64), now: now) == nil)
    }

    @Test func aFastGoalIsNoticed() {
        #expect(WeightGoal(start: 80, startDay: today, target: 72, by: day(-28)).isFast)
        #expect(!WeightGoal(start: 80, startDay: today, target: 76, by: day(-70)).isFast)
        #expect(!WeightGoal(start: 80, startDay: today, target: 60).isFast)
    }
}
