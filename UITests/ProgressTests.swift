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

    func testRecordsOfOneYearAreComparedWithAnother() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.records)
        kulvar.waitFor("records-run")
        XCTAssertFalse(kulvar.element("records-summary").exists)
        // The last whole year: this one has no records yet in its first days.
        let year = Calendar(identifier: .gregorian).component(.year, from: .now) - 1
        kulvar.pick("\(year)", from: "records-year")
        kulvar.waitFor("records-summary")
        XCTAssertTrue(kulvar.text(containing: "\(year - 1)").exists, "the year before is not compared with")
        kulvar.attachScreenshot("records-years", to: self)
        kulvar.pick("Nothing", from: "records-other")
        XCTAssertTrue(kulvar.element("records-summary").waitForNonExistence(timeout: 5))
    }

    func testARaceIsAddedAndDeleted() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.tap("plan-races")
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
        // Its page, with nothing on the list yet.
        kulvar.tap("suggestion-stay")
        let stay = kulvar.waitFor("race-task")
        XCTAssertFalse(stay.isSelected)
        kulvar.press(stay)
        XCTAssertTrue(kulvar.text(containing: "1 of 1 ready").waitForExistence(timeout: 5))
        kulvar.tap("add-task")
        let task = kulvar.waitFor("task-title")
        kulvar.press(task)
        task.typeText("Charge the watch")
        kulvar.tap("save-task")
        XCTAssertTrue(kulvar.text(containing: "1 of 2 ready").waitForExistence(timeout: 5))
        kulvar.attachScreenshot("race-page", to: self)
        kulvar.tap("edit-race")
        kulvar.scrollTo("delete-race", above: 0.9)
        kulvar.tap("delete-race")
        XCTAssertTrue(kulvar.element("delete-race").waitForNonExistence(timeout: 5))
        XCTAssertFalse(race.exists)
    }

    func testWhatARaceStillNeedsIsTickedFromThePlan() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.waitFor("races-card")
        kulvar.attachScreenshot("plan", to: self)
        // Both cards fit on the screen of a phone, which is what they are for.
        XCTAssertTrue(kulvar.element("plan-goals").isHittable)
        let tasks = kulvar.app.descendants(matching: .any).matching(identifier: "open-task")
        XCTAssertTrue(tasks.firstMatch.label.contains("Travel"), tasks.firstMatch.label)
        kulvar.press(tasks.firstMatch)
        XCTAssertTrue(kulvar.text(containing: "3 of 5 ready").waitForExistence(timeout: 5))
        XCTAssertTrue(tasks.firstMatch.label.contains("Health certificate"), tasks.firstMatch.label)
        kulvar.tap("plan-races")
        kulvar.waitFor("races-waiting")
        kulvar.attachScreenshot("races", to: self)
        // In the list a ticked line stays until the next visit, so that it can be opened again.
        let first = tasks.firstMatch
        kulvar.press(first)
        XCTAssertTrue(first.label.contains("Health certificate") && first.isSelected, first.label)
        kulvar.press(first)
        XCTAssertFalse(first.isSelected)
    }

    func testThePlanShowsItsCardsInTheChosenOrder() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        let (workouts, goals) = (kulvar.waitFor("workouts-card"), kulvar.waitFor("goals-card"))
        XCTAssertLessThan(workouts.frame.minY, goals.frame.minY)
        kulvar.scrollTo("customize-plan", above: 0.88)
        kulvar.tap("customize-plan")
        // Taken out and put back, a card comes last.
        kulvar.tap("remove-workouts")
        kulvar.tap("add-workouts")
        kulvar.waitFor("remove-workouts")
        kulvar.attachScreenshot("customize-plan", to: self)
        kulvar.tap("plan-done")
        kulvar.scrollTo("workouts-card")
        XCTAssertGreaterThan(workouts.frame.minY, goals.frame.minY)
    }

    func testACardOfThePlanIsDraggedToAnotherPlace() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.scrollTo("customize-plan", above: 0.88)
        kulvar.tap("customize-plan")
        let (first, last) = (kulvar.waitFor("remove-workouts"), kulvar.waitFor("remove-gear"))
        kulvar.dragCard("Gear", onto: "Workouts")
        kulvar.attachScreenshot("dragged-plan", to: self)
        XCTAssertLessThan(last.frame.minY, first.frame.minY)
        // And once more, in the order that came of it.
        kulvar.dragCard("Goals", onto: "Gear")
        XCTAssertLessThan(kulvar.element("remove-goals").frame.minY, last.frame.minY)
        kulvar.tap("plan-done")
    }

    func testGearIsAddedMadeTheDefaultAndRetired() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.scrollTo("plan-gear", above: 0.6)
        kulvar.attachScreenshot("plan-gear", to: self)
        kulvar.tap("plan-gear")
        kulvar.waitFor("gear-in-use")
        kulvar.waitFor("gear-retired")
        kulvar.attachScreenshot("gear", to: self)
        kulvar.tap("add-gear")
        for (field, text) in [("gear-brand", "Acorn"), ("gear-model", "Glide")] {
            let element = kulvar.waitFor(field)
            kulvar.press(element)
            element.typeText(text)
        }
        kulvar.scrollTo("default-run", above: 0.5)
        kulvar.flip("default-run")
        kulvar.waitFor("since-run")
        kulvar.attachScreenshot("gear-editor", to: self)
        kulvar.tap("save-gear")
        XCTAssertTrue(kulvar.element("save-gear").waitForNonExistence(timeout: 5))
        let gear = kulvar.app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'gear' AND label CONTAINS 'Acorn Glide'")).firstMatch
        XCTAssertTrue(gear.waitForExistence(timeout: 5))
        XCTAssertTrue(gear.label.contains("Default for Run"), gear.label)
        kulvar.press(gear)
        kulvar.waitFor("gear-summary")
        kulvar.attachScreenshot("gear-page", to: self)
        kulvar.scrollTo("retire-gear")
        kulvar.tap("retire-gear")
        kulvar.press(kulvar.app.buttons.matching(NSPredicate(format: "label == 'Retire' AND identifier != 'retire-gear'")).firstMatch)
        kulvar.waitFor("unretire-gear")
        kulvar.tap("edit-gear")
        kulvar.scrollTo("delete-gear", above: 0.9)
        kulvar.tap("delete-gear")
        kulvar.press(kulvar.app.buttons["Delete"].firstMatch)
        XCTAssertTrue(kulvar.element("delete-gear").waitForNonExistence(timeout: 5))
        XCTAssertTrue(gear.waitForNonExistence(timeout: 5))
    }

    func testAPastRaceOpensItsRecording() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.tap("plan-races")
        kulvar.waitFor("races-ahead")
        XCTAssertFalse(kulvar.element("race-result").exists)
        kulvar.choose("Past")
        XCTAssertTrue(kulvar.element("races-ahead").waitForNonExistence(timeout: 5))
        kulvar.attachScreenshot("races-past", to: self)
        kulvar.tap("race-result")
        kulvar.waitFor("summary")
    }

    func testAGoalIsAddedAndDeleted() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.tap("plan-goals")
        kulvar.waitFor("add-goal")
        kulvar.attachScreenshot("goals", to: self)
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

    #if os(iOS)
        func testARaceAndTheSeasonAreSharedAsPictures() {
            let kulvar = KulvarApp(.demo)
            kulvar.waitFor("week-card")
            kulvar.open(.plan)
            kulvar.tap("plan-races")
            kulvar.tap("share-races")
            let picture = kulvar.waitFor("share-card")
            XCTAssertTrue(picture.label.contains("Next"), picture.label)
            kulvar.attachScreenshot("picture-season", to: self)
            kulvar.pick("All past races", from: "picture-race")
            XCTAssertTrue(picture.label.contains("Past races"), picture.label)
            kulvar.attachScreenshot("picture-past", to: self)
            kulvar.choose("Cancel")
            XCTAssertTrue(picture.waitForNonExistence(timeout: 5))

            kulvar.tap("race")
            kulvar.tap("share-race")
            kulvar.waitFor("share-card")
            XCTAssertTrue(picture.label.contains("days to go"), picture.label)
            kulvar.attachScreenshot("picture-race", to: self)
            let hadTraining = picture.label.contains("The last four weeks")
            kulvar.tap("picture-training")
            XCTAssertNotEqual(picture.label.contains("The last four weeks"), hadTraining)
            kulvar.tap("picture-training")
            kulvar.tap("share-send")
            XCTAssertTrue(kulvar.app.otherElements["ActivityListView"].waitForExistence(timeout: 15), "no share sheet")
        }

        func testGoalsAreSharedAsAPicture() {
            let kulvar = KulvarApp(.demo)
            kulvar.waitFor("week-card")
            kulvar.open(.plan)
            kulvar.tap("plan-goals")
            kulvar.tap("share-goals")
            let picture = kulvar.waitFor("share-card")
            let all = picture.label
            kulvar.attachScreenshot("picture-goals", to: self)
            let chips = kulvar.app.buttons.matching(identifier: "picture-goal")
            for index in (1..<chips.count).reversed() where chips.element(boundBy: index).isSelected {
                chips.element(boundBy: index).tap()
            }
            XCTAssertNotEqual(picture.label, all)
            XCTAssertFalse(chips.firstMatch.isEnabled, "the last goal can be taken out")
            kulvar.attachScreenshot("picture-goal", to: self)
            kulvar.tap("share-send")
            XCTAssertTrue(kulvar.app.otherElements["ActivityListView"].waitForExistence(timeout: 15), "no share sheet")
        }
    #endif
}
