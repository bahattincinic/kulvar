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

    func testAGoalIsAddedAndDeleted() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.scrollTo("add-goal", above: 0.7)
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
