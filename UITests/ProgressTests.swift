import XCTest

/// Form, records and goals.
@MainActor
final class ProgressTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testFormExplainsTheDayAndChangesItsRange() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.form)
        kulvar.waitFor("form-chart")
        kulvar.choose("1 year")
        kulvar.waitFor("form-chart")
        XCTAssertTrue(kulvar.text(containing: "Fatigue").exists)
    }

    func testARecordOpensItsActivity() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.records)
        kulvar.waitFor("records-run")
        kulvar.tap("sport-ride")
        kulvar.waitFor("records-ride")
        XCTAssertFalse(kulvar.element("records-run").exists)
        kulvar.tap("record")
        kulvar.waitFor("summary")
    }

    func testARaceIsAddedAndDeleted() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.scrollTo("add-race")
        kulvar.tap("add-race")
        let title = kulvar.waitFor("race-title")
        kulvar.press(title)
        title.typeText("Harbour 10K")
        kulvar.tap("add-race-goal")
        let goal = kulvar.waitFor("race-goal")
        kulvar.press(goal)
        goal.typeText("Under 45")
        kulvar.tap("save-race")
        XCTAssertTrue(kulvar.element("save-race").waitForNonExistence(timeout: 5))
        // In 30 days it comes before the demo's marathon, so it is the one that counts down.
        let race = kulvar.app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'race' AND label CONTAINS 'Harbour 10K'")).firstMatch
        XCTAssertTrue(race.waitForExistence(timeout: 5))
        XCTAssertTrue(race.label.contains("30"), race.label)
        XCTAssertTrue(race.label.contains("Under 45"), race.label)
        kulvar.press(race)
        kulvar.scrollTo("delete-race", above: 0.9)
        kulvar.tap("delete-race")
        XCTAssertTrue(kulvar.element("delete-race").waitForNonExistence(timeout: 5))
        XCTAssertFalse(race.exists)
    }

    func testAPastRaceOpensItsRecording() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.scrollTo("past-races", above: 0.88)
        kulvar.press(kulvar.app.staticTexts["Past races"].firstMatch)
        kulvar.tap("race-result")
        kulvar.waitFor("summary")
    }

    func testAGoalIsAddedAndDeleted() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.scrollTo("add-goal")
        let goals = kulvar.app.descendants(matching: .any).matching(identifier: "goal")
        let count = goals.count
        kulvar.tap("add-goal")
        let amount = kulvar.waitFor("goal-amount")
        kulvar.press(amount)
        amount.typeText("9000")
        kulvar.tap("save-goal")
        XCTAssertTrue(kulvar.element("save-goal").waitForNonExistence(timeout: 5))
        // The new goal is the last one, which can be below the edge of the screen.
        kulvar.scrollTo(goals.element(boundBy: count))
        XCTAssertTrue(goals.element(boundBy: count).label.contains("9,000 km"))
        kulvar.press(goals.element(boundBy: count))
        kulvar.tap("delete-goal")
        XCTAssertTrue(kulvar.element("delete-goal").waitForNonExistence(timeout: 5))
        XCTAssertFalse(goals.matching(NSPredicate(format: "label CONTAINS '9,000 km'")).firstMatch.exists)
    }
}
