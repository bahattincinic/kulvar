import XCTest

/// What the tests of workouts share. They are apart so that they can run side by side.
@MainActor
class WorkoutTestCase: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    /// The button of a question, which has the same name as the one that asked it.
    func press(last title: String, _ kulvar: KulvarApp) {
        kulvar.press(kulvar.app.buttons.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.last!)
    }

    func openWorkouts() -> KulvarApp {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.tap("plan-workouts")
        kulvar.waitFor("screen-workouts")
        return kulvar
    }
}

/// Going along with a session.
final class PlayTests: WorkoutTestCase {
    func testAStrengthSessionIsPlayed() {
        let kulvar = openWorkouts()
        kulvar.attachScreenshot("workouts", to: self)
        kulvar.press(kulvar.text(containing: "Full body strength"))
        kulvar.waitFor("play-workout")
        kulvar.attachScreenshot("strength", to: self)
        kulvar.tap("play-workout")
        XCTAssertEqual(kulvar.waitFor("session-name").label, "Barbell full squat")
        XCTAssertTrue(kulvar.text(containing: "Set 1 of 3").exists)
        // The weight of the last time, not the planned one, and it is remembered for the next set.
        XCTAssertTrue(kulvar.text(containing: "62.5").exists)
        kulvar.tap("weight-more")
        XCTAssertTrue(kulvar.text(containing: "65").waitForExistence(timeout: 3))
        kulvar.attachScreenshot("play-set", to: self)
        kulvar.tap("session-done")
        kulvar.waitFor("more-rest")
        kulvar.attachScreenshot("play-rest", to: self)
        kulvar.tap("session-done")
        XCTAssertTrue(kulvar.text(containing: "Set 2 of 3").waitForExistence(timeout: 3))
        XCTAssertTrue(kulvar.text(containing: "65").exists)
        kulvar.tap("end-session")
        press(last: "End session", kulvar)
        XCTAssertTrue(kulvar.element("session-name").waitForNonExistence(timeout: 5))
        XCTAssertTrue(kulvar.text(containing: "65 kg").waitForExistence(timeout: 3), "the weight is not kept")
    }

    func testASwimIsPlayedToItsEnd() {
        let kulvar = openWorkouts()
        kulvar.press(kulvar.text(containing: "Technique and speed"))
        kulvar.waitFor("play-workout")
        kulvar.attachScreenshot("swim", to: self)
        kulvar.tap("play-workout")
        kulvar.waitFor("session-name")
        kulvar.tap("session-done")
        XCTAssertTrue(kulvar.text(containing: "Catch-up").waitForExistence(timeout: 3))
        kulvar.attachScreenshot("play-drill", to: self)
        let close = kulvar.element("session-close")
        for _ in 0..<60 where !close.exists { kulvar.tap("session-done") }
        kulvar.tap("session-close")
        kulvar.waitFor("play-workout")
    }
}

/// Putting workouts together.
final class WorkoutTests: WorkoutTestCase {
    func testAStrengthWorkoutIsMadeAndDeleted() {
        let kulvar = openWorkouts()
        kulvar.pick("Strength", from: "add-workout")
        let title = kulvar.waitFor("workout-title")
        kulvar.press(title)
        title.typeText("Legs")
        kulvar.tap("add-exercise")
        kulvar.waitFor("screen-exercises")
        let search = kulvar.waitFor("search")
        kulvar.press(search)
        search.typeText("goblet")
        kulvar.tap("pick")
        kulvar.waitFor("save-workout")
        kulvar.attachScreenshot("edit-strength", to: self)
        kulvar.tap("save-workout")
        let made = kulvar.text(containing: "Legs")
        XCTAssertTrue(made.waitForExistence(timeout: 5))
        kulvar.press(made)
        kulvar.tap("workout-more")
        kulvar.press(kulvar.element("delete-workout"))
        press(last: "Delete workout", kulvar)
        kulvar.waitFor("screen-workouts")
        XCTAssertFalse(kulvar.text(containing: "Legs").exists)
    }

    func testASwimIsMadeWithADrill() {
        let kulvar = openWorkouts()
        kulvar.pick("Swim", from: "add-workout")
        kulvar.waitFor("workout-title")
        kulvar.attachScreenshot("edit-swim", to: self)
        kulvar.press(kulvar.app.descendants(matching: .any).matching(identifier: "edit-step").element(boundBy: 1))
        kulvar.waitFor("choose-drill")
        kulvar.tap("choose-drill")
        kulvar.waitFor("screen-drills")
        kulvar.tap("pick")
        kulvar.waitFor("choose-drill")
        kulvar.attachScreenshot("edit-step", to: self)
    }
}

/// The exercises and the drills.
final class LibraryTests: WorkoutTestCase {
    func testTheLibrariesAreSearched() {
        let kulvar = openWorkouts()
        kulvar.tap("library-exercises")
        kulvar.waitFor("screen-exercises")
        kulvar.tap("muscle-quads")
        kulvar.waitFor("exercise")
        kulvar.attachScreenshot("exercises", to: self)
        kulvar.tap("exercise")
        kulvar.waitFor("screen-exercise")
        kulvar.tap("slow-motion")
        kulvar.attachScreenshot("exercise", to: self)
        for _ in 0..<2 { kulvar.press(kulvar.app.navigationBars.buttons.firstMatch) }
        kulvar.tap("library-drills")
        kulvar.waitFor("screen-drills")
        kulvar.tap("stroke-backstroke")
        kulvar.waitFor("drill")
        kulvar.attachScreenshot("drills", to: self)
        kulvar.tap("drill")
        kulvar.waitFor("screen-drill")
        kulvar.attachScreenshot("drill", to: self)
    }
}
