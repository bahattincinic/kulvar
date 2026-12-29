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
