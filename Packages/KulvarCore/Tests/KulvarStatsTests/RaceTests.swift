import Foundation
import KulvarModel
import KulvarStats
import Testing

@Suite struct RaceTests {
    /// 21 September 2026, 14:13.
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func race(_ days: Double, _ kind: Race.Kind = .marathon) -> Race {
        Race(title: "\(Int(days))", on: now.addingTimeInterval(days * 86_400), kind: kind)
    }

    @Test func countsWholeDays() {
        #expect(race(0).daysLeft(now: now) == 0)
        let tomorrow = Race(title: "", on: now.addingTimeInterval(10 * 3600), kind: .marathon)
        #expect(tomorrow.daysLeft(now: now) == 1)
        #expect(race(40).daysLeft(now: now) == 40)
        #expect(race(-1).daysLeft(now: now) == -1)
    }

    @Test func aChosenRecordingIsFoundAgainAfterTheSourceChanged() {
        func activity(_ id: Int64, at seconds: Double) -> Activity {
            let date = now.addingTimeInterval(seconds)
            return Activity(id: id, name: "", typeKey: "running", start: date, localStart: date, duration: 100)
        }
        var races = [race(-3), race(-9), race(-12)]
        races[0].recording = .activity(1)
        races[1].recording = .activity(99)
        // Chosen before the start was kept: it is noted while the activity is still there.
        #expect(races.follow([activity(1, at: 0)]) == [races[0].id])
        #expect(races[0].recordingStart == now)
        let before = races[0]
        #expect(races.follow([activity(1, at: 0)]).isEmpty)

        #expect(races.follow([]).isEmpty, "nothing to move to while the new source is read")
        #expect(races.follow([activity(70, at: 3600), activity(71, at: 20)]) == [races[0].id])
        #expect(races[0].recording == .activity(71))
        #expect(races[1].recording == .activity(99) && races[2].recording == .automatic)
        // The device with the former source has the same one under its own number.
        #expect(races[0].numbered(like: before) == before)
        var other = before
        other.recordingStart = now.addingTimeInterval(3600)
        #expect(races[0].numbered(like: other) == races[0])
    }

    @Test func aChosenRecordingWins() throws {
        func activity(_ id: Int64, day: Double, km: Double = 42.4) -> Activity {
            let date = now.addingTimeInterval(day * 86_400)
            return Activity(id: id, name: "Run", typeKey: "running", start: date, localStart: date, duration: 100, distance: km * 1000)
        }
        let (fitting, other) = (activity(1, day: -3), activity(2, day: -2))
        var race = race(-3)
        #expect(race.isRecorded(by: fitting, among: [fitting, other]))
        race.recording = .activity(2)
        #expect(race.result(in: [fitting, other]) == other)
        #expect(!race.isRecorded(by: fitting, among: [fitting, other]))
        #expect(race.result(in: [fitting]) == fitting, "looks by day when the chosen one is gone")
        race.recording = .none
        #expect(race.result(in: [fitting]) == nil)
        #expect(try JSONDecoder().decode(Race.self, from: JSONEncoder().encode(race)) == race)

        let made = Race(for: fitting)
        #expect(made.kind == .marathon && made.recording == .activity(1) && made.daysLeft(now: now) == -3)
        #expect(Race.Kind(for: activity(3, day: 0, km: 10.1)) == .tenK)
        #expect(Race.Kind(for: activity(3, day: 0, km: 14)) == .otherRun)
    }

    @Test func splitsAroundToday() {
        let races = [race(30), race(-20), race(0), race(-3), race(5)]
        #expect(races.upcoming(now: now).map(\.title) == ["0", "5", "30"])
        #expect(races.past(now: now).map(\.title) == ["-3", "-20"])
    }

    @Test func findsItsRecording() {
        func activity(_ id: Int64, _ type: String, _ date: Date, _ duration: Double) -> Activity {
            Activity(id: id, name: "", typeKey: type, start: date, localStart: date, duration: duration)
        }
        let activities = [
            activity(1, "running", now, 600), activity(2, "running", now.addingTimeInterval(3600), 9000),
            activity(3, "cycling", now, 20_000), activity(4, "running", now.addingTimeInterval(86_400), 10_000),
        ]
        #expect(race(0).result(in: activities)?.id == 2)
        #expect(race(0, .openWater).result(in: activities) == nil)
        #expect(race(0, .other).result(in: activities)?.id == 3)
    }

    @Test func countsTheFourWeeksBeforeIt() {
        func activity(_ id: Int64, _ type: String, _ days: Double, _ duration: Double, _ distance: Double) -> Activity {
            let date = now.addingTimeInterval(days * 86_400)
            var activity = Activity(id: id, name: "", typeKey: type, start: date, localStart: date, duration: duration)
            activity.distance = distance
            return activity
        }
        let activities = [
            activity(1, "running", -1, 3600, 10_000), activity(2, "running", -20, 7200, 20_000),
            activity(3, "cycling", -2, 9000, 60_000), activity(4, "running", -40, 9000, 30_000),
        ]
        let run = race(30).buildUp(activities, now: now)
        #expect(run?.perWeek == 7500)
        #expect(run?.longest.id == 2)
        // Every sport counts for a triathlon, in time.
        let triathlon = race(30, .olympicTriathlon).buildUp(activities, now: now)
        #expect(triathlon?.perWeek == 4950)
        #expect(triathlon?.longest.id == 3)
        // Once it is over, the weeks before the race and not before today.
        #expect(race(-15).buildUp(activities, now: now)?.perWeek == 12_500)
        #expect(race(30, .poolSwim).buildUp(activities, now: now) == nil)
    }

    @Test func racesSavedBeforeTheChecklistStillOpen() throws {
        let old = """
            [{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"Old","day":812000000,"kind":"marathon","note":"n","goals":["g"]}]
            """
        let race = try #require(try JSONDecoder().decode([Race].self, from: Data(old.utf8)).first)
        #expect(race.title == "Old" && race.goals == ["g"] && race.tasks.isEmpty && race.place.isEmpty && !race.isAnnounced)
        var changed = race
        changed.tasks = [Race.Task(title: "Hotel", reminder: now)]
        #expect(try JSONDecoder().decode(Race.self, from: JSONEncoder().encode(changed)) == changed)
    }

    @Test func remindsOnlyOfWhatIsStillToDo() {
        var soon = race(5)
        soon.isAnnounced = true
        soon.tasks = [
            Race.Task(title: "Hotel", reminder: now.addingTimeInterval(2 * 86_400)),
            Race.Task(title: "Done", isDone: true, reminder: now.addingTimeInterval(2 * 86_400)),
            Race.Task(title: "This morning is over", reminder: now), Race.Task(title: "Some day"),
        ]
        var over = race(-3)
        over.tasks = [Race.Task(title: "Late", reminder: now.addingTimeInterval(86_400))]
        let reminders = [over, soon].reminders(now: now)
        // A week before has passed, a day before has not.
        #expect(reminders.map(\.subject) == [.task(soon.tasks[0]), .race])
        #expect(reminders.map(\.daysLeft) == [3, 1])
    }

    @Test func listsWhatIsLeftToArrangeOverAllRaces() {
        var near = race(5), far = race(40), over = race(-3)
        near.tasks = [Race.Task(title: "By the race"), Race.Task(title: "Done", isDone: true)]
        far.tasks = [
            Race.Task(title: "Late", reminder: now.addingTimeInterval(-86_400)),
            Race.Task(title: "Next month", reminder: now.addingTimeInterval(30 * 86_400)),
        ]
        over.tasks = [Race.Task(title: "Too late")]
        let races = [far, over, near]
        let open = races.openTasks(now: now)
        #expect(open.map(\.task.title) == ["Late", "By the race", "Next month"])
        #expect(open.map { $0.isDue(now: now) } == [true, false, false])
        #expect(races.openTasks(now: now, keeping: [near.tasks[1].id]).map(\.task.title) == ["Late", "By the race", "Done", "Next month"])
    }
}
