import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct JournalTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private func day(_ offset: Double) -> Date { now.addingTimeInterval(offset * 86_400) }

    private func activity(_ id: Int64, _ type: String = "running", day offset: Double, distance: Double = 10_000) -> Activity {
        Activity(id: id, name: "", typeKey: type, start: day(offset), localStart: day(offset), duration: 3000, distance: distance)
    }

    @Test func keepsNotesAndForgetsEmptyOnes() throws {
        var journal = Journal()
        let run = activity(1, day: 0)
        var entry = journal.entry(run)
        entry.note = "Windy"
        journal.save(entry)
        #expect(journal.note(run) == "Windy")
        let copy = try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(journal))
        #expect(copy == journal)
        entry.note = ""
        journal.save(entry)
        #expect(journal == Journal())
    }

    @Test func entriesFollowTheirActivityToAnotherSource() {
        var journal = Journal()
        var entry = journal.entry(activity(1, day: 0))
        entry.note = "Windy"
        journal.save(entry)
        // The same session under another number, begun some seconds later, and one from another day.
        var moved = activity(77, day: 0)
        moved.start += 20
        let hasMoved = journal.follow([activity(76, day: -1), moved])
        #expect(hasMoved)
        #expect(journal.note(moved) == "Windy")
        for list in [[moved], []] {
            let hasMovedAgain = journal.follow(list)
            #expect(!hasMovedAgain)
        }
        #expect(journal.note(moved) == "Windy", "an empty list loses nothing")
    }

    @Test func newGearTakesOverFromItsDay() {
        var journal = Journal()
        let (old, new) = (Gear(kind: .shoes, name: "Old", startDistance: 100_000), Gear(kind: .shoes, brand: "Acme", model: "Two"))
        journal.save(old)
        journal.save(new)
        journal.setDefault(old.id, for: .run, from: day(-100))
        journal.setDefault(new.id, for: .run, from: day(-10))
        let runs = [activity(4, day: -1), activity(3, day: -20), activity(2, day: -30), activity(1, day: -200)]
        #expect(runs.map { journal.gear(for: $0)?.title } == ["Acme Two", "Old", "Old", nil])
        #expect(journal.gear(for: activity(9, "cycling", day: -1)) == nil)
        #expect(journal.sports(of: new.id) == [.run])
        #expect(journal.sports(of: old.id).isEmpty)
        #expect(journal.use(runs).map(\.distance) == [120_000, 10_000])
    }

    @Test func aChoiceByHandWins() {
        var journal = Journal()
        let (daily, racing) = (Gear(kind: .shoes, name: "Daily"), Gear(kind: .shoes, name: "Racing"))
        journal.save(daily)
        journal.save(racing)
        journal.setDefault(daily.id, for: .run, from: day(-100))
        let run = activity(1, day: -5)
        var entry = journal.entry(run)
        entry.gear = .gear(racing.id)
        journal.save(entry)
        #expect(journal.gear(for: run) == racing)
        entry.gear = .none
        journal.save(entry)
        #expect(journal.gear(for: run) == nil)
        entry.gear = .gear(racing.id)
        journal.save(entry)
        journal.remove(racing.id)
        #expect(journal.gear(for: run) == daily, "back to the default once the gear is deleted")
    }

    @Test func retiredGearKeepsItsPast() {
        var journal = Journal()
        let bike = Gear(kind: .bike, name: "Bike", limit: 40_000)
        journal.save(bike)
        journal.setDefault(bike.id, for: .ride, from: day(-100))
        journal.retire(bike.id, now: now)
        #expect(journal.gear(for: activity(1, "cycling", day: -5))?.isRetired == true)
        #expect(journal.gear(for: activity(2, "cycling", day: 5)) == nil)
        #expect(journal.sports(of: bike.id).isEmpty)
        #expect(journal.use([activity(1, "cycling", day: -5)])[0].share == 0.25)
    }
}
