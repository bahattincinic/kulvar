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

    func testASwimShowsPoolLengthsAndNoMap() {
        let kulvar = openFirst(sport: "swim", named: "Pool intervals")
        kulvar.scrollTo("pool-lengths")
        XCTAssertFalse(kulvar.element("route-map").exists)
    }

    func testTheOverviewOpensASessionFromTheCalendar() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("recent-weeks")
        kulvar.scrollTo("calendar-session")
        kulvar.tap("calendar-session")
        kulvar.waitFor("summary")
    }

    func testActivitiesSwitchToACalendar() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.activities)
        kulvar.choose("List")
        kulvar.waitFor("activity-row")
        kulvar.choose("Calendar")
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
        // Which sports the demo did this week depends on the weekday; the last lane is always one it did lately.
        let lane = kulvar.app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'lane-'")).firstMatch
        XCTAssertTrue(lane.waitForExistence(timeout: 10))
        let sport = lane.identifier.replacingOccurrences(of: "lane-", with: "")
        kulvar.press(lane)
        XCTAssertTrue(kulvar.waitFor("dates").label.contains("This week"))
        XCTAssertTrue(kulvar.waitFor("sport-\(sport)").isSelected)
    }

    func testADayOfTheYearOpensItsActivities() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.scrollTo("calendar-card", above: 0.5)
        let days = kulvar.app.descendants(matching: .any).matching(identifier: "training-day")
        let day = days.element(boundBy: days.count - 1)
        let name = day.label
        kulvar.press(day)
        #if os(iOS)
            kulvar.tap("open-day")
        #endif
        XCTAssertEqual(kulvar.waitFor("dates").label, name)
        kulvar.choose("List")
        kulvar.waitFor("activity-row")
        XCTAssertLessThan(kulvar.app.descendants(matching: .any).matching(identifier: "activity-row").count, 4)
        kulvar.tap("clear-dates")
        XCTAssertTrue(kulvar.element("clear-dates").waitForNonExistence(timeout: 5))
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
        kulvar.waitFor("year-card")
        kulvar.tap("customize")
        kulvar.tap("remove-year")
        kulvar.tap("remove-races")
        kulvar.scrollTo("add-form", above: 0.9)
        kulvar.tap("add-form")
        kulvar.waitFor("remove-form")
        #if os(iOS)
            XCTAssertTrue(kulvar.app.buttons["Reorder Form"].waitForExistence(timeout: 5), "a new card cannot be moved")
        #endif
        kulvar.attachScreenshot("customize", to: self)
        kulvar.tap("overview-done")
        XCTAssertTrue(kulvar.element("year-card").waitForNonExistence(timeout: 5))
        XCTAssertFalse(kulvar.element("races-card").exists)
        kulvar.scrollTo("form-card")
        kulvar.attachScreenshot("form-card", to: self)
        kulvar.tap("form-card")
        kulvar.waitFor("form-chart")
        kulvar.open(.overview)
        kulvar.tap("customize")
        kulvar.tap("reset-overview")
        kulvar.tap("overview-done")
        kulvar.waitFor("year-card")
    }
}
