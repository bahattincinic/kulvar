import XCTest

/// Finding an activity and reading it.
@MainActor
final class ActivityTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testARideShowsItsMapChartsAndLaps() {
        let kulvar = openFirst(sport: "ride", named: "Sella Ronda")
        kulvar.waitFor("route-map")
        kulvar.tap("open-map")
        kulvar.tap("close-map")
        kulvar.scrollTo("chart-elevation")
        kulvar.scrollTo("chart-speed")
        kulvar.scrollTo("power-curve")
        kulvar.scrollTo("zones")
        kulvar.scrollTo("power-zones")
        kulvar.scrollTo("lap-2")
    }

    func testChoosingALapMarksItAboveTheCharts() {
        let kulvar = openFirst(sport: "ride", named: "Sella Ronda")
        kulvar.waitFor("route-map")
        kulvar.scrollTo("lap-2")
        kulvar.tap("lap-2")
        XCTAssertTrue(kulvar.waitFor("chosen-lap").label.contains("Lap 2"))
        XCTAssertTrue(kulvar.element("chosen-lap").label.contains(" W"), "a ride's lap has its power")
        XCTAssertGreaterThan(kulvar.element("chosen-lap").frame.minY, 100, "hidden under the toolbar")
        kulvar.tap("clear-lap")
        XCTAssertTrue(kulvar.element("chosen-lap").waitForNonExistence(timeout: 5))
    }

    func testARideExportsAsGPX() {
        let kulvar = openFirst(sport: "ride", named: "Sella Ronda")
        kulvar.waitFor("route-map")
        kulvar.tap("export")
        let gpx = kulvar.app.buttons["GPX for other apps"].firstMatch
        XCTAssertTrue(gpx.waitForExistence(timeout: 5))
        kulvar.press(gpx)
        // The system's own save screen, with the name already filled in.
        let name = NSPredicate(format: "label CONTAINS 'Sella Ronda' OR value CONTAINS 'Sella Ronda'")
        let save = kulvar.app.buttons.matching(NSPredicate(format: "label IN {'Save', 'Move', 'Export'}")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 15), "no save screen")
        XCTAssertTrue(kulvar.app.descendants(matching: .any).matching(name).firstMatch.exists)
    }

    #if os(iOS)
        func testARideIsSharedAsAPicture() {
            let kulvar = openFirst(sport: "ride", named: "Sella Ronda")
            kulvar.waitFor("route-map")
            kulvar.tap("export")
            kulvar.tap("share-picture")
            let story = kulvar.waitFor("share-card")
            XCTAssertTrue(story.label.contains("Sella Ronda"))
            kulvar.attachScreenshot("share-story", to: self)
            kulvar.press(kulvar.app.buttons["Post"].firstMatch)
            kulvar.attachScreenshot("share-post", to: self)
            kulvar.press(kulvar.app.switches["share-route"].switches.firstMatch)
            // On a map, both ends of the route stay hidden until somebody wants them seen.
            kulvar.press(kulvar.app.buttons["Map"].firstMatch)
            XCTAssertEqual(kulvar.waitFor("share-hide-ends").value as? String, "1")
            XCTAssertTrue(kulvar.text(containing: "300 metres").waitForExistence(timeout: 5))
            let send = kulvar.element("share-send")
            let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: send)
            wait(for: [ready], timeout: 30)
            kulvar.attachScreenshot("share-map", to: self)
            kulvar.tap("share-send")
            // The system's own list of apps to send it to.
            XCTAssertTrue(kulvar.app.otherElements["ActivityListView"].waitForExistence(timeout: 15), "no share sheet")
            kulvar.attachScreenshot("share-system", to: self)
        }
    #endif

    func testANoteIsWrittenAndFoundAgain() {
        let kulvar = openFirst(sport: "ride", named: "Sella Ronda")
        kulvar.tap("note")
        let text = kulvar.waitFor("note-text")
        kulvar.press(text)
        text.typeText("Quince on the climb")
        kulvar.tap("save-note")
        XCTAssertTrue(kulvar.element("save-note").waitForNonExistence(timeout: 5))
        XCTAssertTrue(kulvar.waitFor("note").label.contains("Quince"), kulvar.element("note").label)
        kulvar.scrollTo("note", above: 0.6)
        kulvar.attachScreenshot("note", to: self)
        kulvar.back()
        let search = kulvar.waitFor("search")
        kulvar.press(search)
        search.typeText("quince")
        let rows = kulvar.app.descendants(matching: .any).matching(identifier: "activity-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("Has a note"), rows.firstMatch.label)
    }

    func testAnActivityGetsOtherGear() {
        let kulvar = openFirst(sport: "ride", named: "Sella Ronda")
        XCTAssertTrue(kulvar.waitFor("activity-gear").label.contains("Rüzgâr"), "the sport's default")
        kulvar.scrollTo("activity-gear", above: 0.7)
        kulvar.pick("Race day", from: "activity-gear")
        XCTAssertTrue(kulvar.waitFor("activity-gear").label.contains("Race day"))
        kulvar.attachScreenshot("journal", to: self)
        kulvar.pick("Use the default", from: "activity-gear")
        XCTAssertTrue(kulvar.waitFor("activity-gear").label.contains("Rüzgâr"))
    }

    func testAnActivityIsMarkedAsARaceAndAddedToThePlan() {
        let kulvar = openFirst(sport: "ride", named: "Sella Ronda")
        kulvar.scrollTo("is-race", above: 0.6)
        kulvar.flip("is-race")
        kulvar.pick("Add it to the plan", from: "activity-race")
        XCTAssertEqual(kulvar.waitFor("race-title").value as? String, "Sella Ronda")
        kulvar.tap("save-race")
        XCTAssertTrue(kulvar.element("save-race").waitForNonExistence(timeout: 5))
        XCTAssertTrue(kulvar.waitFor("activity-race").label.contains("Sella Ronda"), kulvar.element("activity-race").label)
        kulvar.attachScreenshot("race-linked", to: self)
        kulvar.tap("open-race")
        kulvar.waitFor("race-page-result")
        kulvar.back()
        kulvar.waitFor("activity-race")
        kulvar.back()
        kulvar.tap("sport-all")
        kulvar.tap("races-only")
        kulvar.attachScreenshot("races-only", to: self)
        // This one, and the half marathon of the demo's plan.
        let rows = kulvar.app.descendants(matching: .any).matching(identifier: "activity-row")
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows.firstMatch.label.contains("Race"), rows.firstMatch.label)
    }

    func testARunShowsHowItWasRun() {
        let kulvar = openFirst(sport: "run", named: "Long run")
        kulvar.waitFor("route-map")
        kulvar.scrollTo("form-contact", above: 0.5)
        XCTAssertTrue(kulvar.waitFor("form-cadence").isSelected)
        kulvar.waitFor("chart-cadence")
        kulvar.attachScreenshot("running-form", to: self)
        kulvar.tap("form-contact")
        kulvar.waitFor("chart-ground-contact")
        XCTAssertTrue(kulvar.element("form-contact").label.contains("ms"))
        // With two columns the details are beside the charts, and by now above the screen.
        let details = kulvar.waitFor("summary")
        if details.frame.minY > 0 { kulvar.scrollTo("summary", above: 0.3) }
        kulvar.attachScreenshot("run-details", to: self)
    }

    func testASwimShowsPoolLengthsAndNoMap() {
        let kulvar = openFirst(sport: "swim", named: "Pool intervals")
        kulvar.scrollTo("pool-lengths")
        kulvar.scrollTo("stroke")
        kulvar.attachScreenshot("swim", to: self)
        XCTAssertFalse(kulvar.element("route-map").exists)
    }

    func testTheOverviewShowsEachDayAndOpensItsSessions() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        // A whole week, so that every weekday has something to choose from.
        kulvar.tap("week-previous")
        XCTAssertTrue(kulvar.text(containing: "Last week").waitForExistence(timeout: 5))
        kulvar.scrollTo("daily-card", above: 0.5)
        let sunday = kulvar.app.descendants(matching: .any).matching(identifier: "day").element(boundBy: 6)
        kulvar.press(sunday)
        XCTAssertTrue(sunday.isSelected)
        let row = kulvar.app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'activity-row' AND label CONTAINS 'Long run'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Sunday's long run is missing")
        kulvar.scrollTo(row)
        kulvar.press(row)
        kulvar.waitFor("summary")
    }

    func testActivitiesSwitchToACalendar() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.activities)
        kulvar.choose("List")
        kulvar.waitFor("activity-row")
        kulvar.choose("Calendar")
        kulvar.attachScreenshot("activities-calendar", to: self)
        kulvar.waitFor("calendar-week")
        kulvar.tap("sport-swim")
        kulvar.tap("calendar-session")
        kulvar.waitFor("summary")
    }

    private func openFirst(sport: String, named name: String) -> KulvarApp {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.activities)
        kulvar.choose("List")  // the last choice is remembered between launches
        kulvar.tap("sport-\(sport)")
        let row = kulvar.app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'activity-row' AND label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no \(name) in the list")
        kulvar.press(row)
        kulvar.waitFor("summary")
        return kulvar
    }
}

/// Getting from the overview to the activities behind a number, and narrowing the list down.
@MainActor
final class FilterTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testASportsLaneOpensItsActivitiesOfTheWeek() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        // Which sports the demo did this week depends on the weekday.
        kulvar.scrollTo("sports-card", above: 0.7)
        let lane = kulvar.app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'lane-'")).firstMatch
        XCTAssertTrue(lane.waitForExistence(timeout: 10))
        let sport = lane.identifier.replacingOccurrences(of: "lane-", with: "")
        kulvar.press(lane)
        kulvar.waitFor("clear-dates")
        XCTAssertTrue(kulvar.waitFor("dates").label.contains("This week"), kulvar.element("dates").label)
        XCTAssertTrue(kulvar.waitFor("sport-\(sport)").isSelected)
    }

    func testADayOfTheYearOpensItsActivities() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.addCard("calendar")
        // The card is the last one, so what comes after it shows that all of it is in view.
        kulvar.scrollTo("customize", above: 0.88)
        kulvar.waitFor("calendar-card")
        let days = kulvar.app.descendants(matching: .any).matching(identifier: "training-day")
        let day = days.element(boundBy: days.count - 1)
        let name = day.label
        kulvar.press(day)
        #if os(iOS)
            kulvar.tap("open-day")
        #endif
        kulvar.waitFor("clear-dates")
        XCTAssertTrue(kulvar.waitFor("dates").label.contains(name), kulvar.element("dates").label)
        kulvar.choose("List")
        kulvar.waitFor("activity-row")
        XCTAssertLessThan(kulvar.app.descendants(matching: .any).matching(identifier: "activity-row").count, 4)
        kulvar.tap("clear-dates")
        XCTAssertTrue(kulvar.element("clear-dates").waitForNonExistence(timeout: 5))
    }

    func testTheLastWeeksAreShownForASport() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        XCTAssertFalse(kulvar.element("progress-card").exists, "it has to be chosen first")
        kulvar.addCard("progress")
        kulvar.scrollTo("customize", above: 0.88)
        kulvar.pick("Run", from: "progress-sport")
        let distance = kulvar.waitFor("progress-figures").staticTexts.firstMatch
        XCTAssertTrue(distance.waitForExistence(timeout: 5))
        kulvar.attachScreenshot("progress", to: self)
        kulvar.press(kulvar.element("progress-chart"), at: CGVector(dx: 0.3, dy: 0.5))
        XCTAssertFalse(kulvar.waitFor("progress-card").staticTexts["This week"].exists, "another week is chosen")
        kulvar.attachScreenshot("progress-week", to: self)
        kulvar.tap("progress-more")
        kulvar.waitFor("volume-chart")
    }

    func testCardsForEffortRhythmWeightAndPlayingAreAdded() {
        let kulvar = KulvarApp(.demo, more: ["-demo-body", "YES"])
        kulvar.waitFor("week-card")
        for card in ["intensity", "rhythm", "weight", "play"] { kulvar.addCard(card) }
        for region in ["intensity-card", "rhythm-card", "overview-weight", "play-card"] {
            // The last ones are short, so the page may end before they are any higher.
            kulvar.scrollTo(region, above: 0.85)
            kulvar.attachScreenshot(region, to: self)
        }
        kulvar.tap("play-summary")
        kulvar.waitFor("player")
    }

    func testTheWeightCardIsOnlyOfferedOnceWeightIsOn() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.openCustomize()
        kulvar.scrollTo("add-rhythm", above: 0.9)
        XCTAssertFalse(kulvar.element("add-weight").exists)
    }

    func testTheListIsLimitedToDates() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.activities)
        kulvar.choose("List")
        kulvar.tap("dates")
        kulvar.waitFor("dates-from")
        kulvar.attachScreenshot("dates", to: self)
        kulvar.tap("dates-last-year")
        XCTAssertTrue(kulvar.element("dates-from").waitForNonExistence(timeout: 5))
        XCTAssertTrue(kulvar.element("dates").label.contains("Last year"))
        let year = Calendar.current.component(.year, from: .now) - 1
        XCTAssertTrue(kulvar.text(containing: "December \(year)").waitForExistence(timeout: 5))
        XCTAssertFalse(kulvar.text(containing: "December \(year + 1)").exists)
        kulvar.attachScreenshot("filtered", to: self)
    }

    func testTheOverviewShowsTheCardsThatAreChosen() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.openCustomize()
        kulvar.tap("remove-year")
        kulvar.scrollTo("add-form", above: 0.9)
        kulvar.tap("add-form")
        kulvar.waitFor("remove-form")
        #if os(iOS)
            let handle = kulvar.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder' AND label CONTAINS 'Form'"))
            XCTAssertTrue(handle.firstMatch.waitForExistence(timeout: 5), "a new card cannot be moved")
        #endif
        kulvar.attachScreenshot("customize", to: self)
        kulvar.tap("overview-done")
        XCTAssertTrue(kulvar.element("year-card").waitForNonExistence(timeout: 5))
        kulvar.scrollTo("form-card")
        kulvar.tap("form-card")
        kulvar.waitFor("form-chart")
        kulvar.open(.overview)
        kulvar.openCustomize()
        kulvar.tap("reset-overview")
        kulvar.tap("overview-done")
        kulvar.waitFor("year-card")
        XCTAssertFalse(kulvar.element("form-card").exists)
    }
}
