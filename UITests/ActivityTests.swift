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
        kulvar.scrollTo("zones")
        kulvar.scrollTo("laps")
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
