import Foundation
import GRDB
import KulvarModel
import Testing

@testable import KulvarStorage

private let first = Calendar.trainingDay("2026-09-01")!
private func day(_ number: Int) -> Date { first.addingTimeInterval(Double(number) * 86_400) }

@Test func daysAreReplacedFromADayOn() async throws {
    let store = try ActivityStore()
    try await store.replaceDays(from: first, with: (0..<5).map { DailyHealth(day: day($0), sleep: 7 * 3600, steps: Double($0)) })
    // The fourth day is gone at the source, and an empty one is not worth a row.
    try await store.replaceDays(from: day(3), with: [DailyHealth(day: day(4), steps: 90), DailyHealth(day: day(5)), DailyHealth(day: day(1), steps: 7)])
    let days = try await store.days()
    #expect(days.map(\.day) == [day(0), day(1), day(2), day(4)])
    #expect(days.map(\.steps) == [0, 1, 2, 90])
    try await store.set(.now, for: .lastDays)
    try await store.deleteDays(of: .source)
    #expect(try await store.days().isEmpty)
    #expect(try await store.date(for: .lastDays) == nil)
}

@Test func daysOfTwoPlacesAreKeptApart() async throws {
    let store = try ActivityStore()
    try await store.replaceDays(from: first, with: [DailyHealth(day: day(0), sleep: 1, steps: 10), DailyHealth(day: day(1), steps: 11)])
    try await store.replaceDays(from: first, of: .appleHealth, with: [DailyHealth(day: day(0), steps: 20)])
    try await store.replaceDays(from: day(1), with: [])
    #expect(try await store.days().map(\.steps) == [10])
    #expect(try await store.days(from: .appleHealth).map(\.steps) == [20])
    try await store.set(.now, for: .lastDays)
    try await store.set(.now, for: .health(.steps))
    try await store.deleteDays(of: .appleHealth)
    #expect(try await store.days(from: .appleHealth).isEmpty)
    #expect(try await store.days().count == 1)
    #expect(try await store.date(for: .health(.steps)) == nil)
    #expect(try await store.date(for: .lastDays) != nil)
}

@Test func eachMeasureComesFromOnePlace() {
    let source = [DailyHealth(day: day(0), sleep: 7, deepSleep: 1, variability: 50, steps: 10), DailyHealth(day: day(1), steps: 11)]
    let health = [DailyHealth(day: day(0), sleep: 8, steps: 20), DailyHealth(day: day(2), sleep: 6, variability: 30)]
    let days = DailyHealth.combined(source, health, taking: [.sleep])
    // No deep sleep of one night beside the length of another, and nothing for the steps of the third day.
    #expect(days == [DailyHealth(day: day(0), sleep: 8, variability: 50, steps: 10), DailyHealth(day: day(1), steps: 11), DailyHealth(day: day(2), sleep: 6)])
    #expect(DailyHealth.combined(source, health, taking: []) == source)
    #expect(DailyHealth.combined(source, health, taking: Set(RecoveryMeasure.allCases)) == health)
}

@Test func daysReadBeforeBelongToTheSource() throws {
    let database = try DatabaseQueue()
    try Schema.migrator.migrate(database, upTo: "v7: source")
    try database.write { try $0.execute(sql: "INSERT INTO dailyHealth (day, sleep, deepSleep, steps) VALUES (?, 7, 1, 90)", arguments: [first]) }
    try Schema.migrator.migrate(database)
    let row = try #require(try database.read { try Row.fetchOne($0, sql: "SELECT * FROM dailyHealth") })
    let origin: String = row["origin"]
    let day: Date = row["day"]
    let values: [Double?] = [row["sleep"], row["deepSleep"], row["remSleep"], row["steps"]]
    #expect(origin == "source")
    #expect(day == first)
    #expect(values == [7, 1, nil, 90])
}

@Test func weightsOfTwoPlacesAreKeptApart() async throws {
    let store = try ActivityStore()
    let weights = [BodyWeight(day: day(0), kilograms: 75), BodyWeight(day: day(1), kilograms: 0.4)]
    try await store.replaceWeights(from: first, of: .source, with: weights)
    try await store.replaceWeights(from: first, of: .appleHealth, with: [BodyWeight(day: day(0), kilograms: 76)])
    #expect(try await store.weights(from: .source).map(\.kilograms) == [75])
    try await store.deleteWeights(of: .source)
    #expect(try await store.weights(from: .source).isEmpty)
    #expect(try await store.weights(from: .appleHealth).map(\.kilograms) == [76])
    try await store.erase()
    #expect(try await store.weights(from: .appleHealth).isEmpty)
}

@Test func aDatabaseOfAnOlderVersionGetsRoomForDays() throws {
    let database = try DatabaseQueue()
    try Schema.migrator.migrate(database, upTo: "v4: races")
    try database.write { try $0.execute(sql: "INSERT INTO syncState (key, value) VALUES ('lastSync', '2026-09-01 00:00:00.000')") }
    try Schema.migrator.migrate(database)
    #expect(try database.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM syncState") } == 1)
    #expect(try database.read { try $0.tableExists("dailyHealth") && $0.tableExists("bodyWeight") })
}
