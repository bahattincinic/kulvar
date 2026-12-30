import XCTest

/// Not a check: takes the README pictures from demo data. Run it with Scripts/screenshots.sh.
@MainActor
final class Screenshots: XCTestCase {
    func testTakeScreenshots() {
        let isTurkish = ProcessInfo.processInfo.environment["KULVAR_LANGUAGE"] == "tr"
        let kulvar = isTurkish
            ? KulvarApp(.demo, language: "tr", locale: "tr_TR") : KulvarApp(.demo)
        kulvar.waitFor("week-card")
        _ = kulvar.element("synced").waitForExistence(timeout: 20)
        kulvar.attachScreenshot("overview", to: self)
        kulvar.scrollTo("year-card", above: 0.6)
        kulvar.attachScreenshot("year", to: self)
        kulvar.open(.plan)
        kulvar.waitFor("goals-card")
        kulvar.attachScreenshot("plan", to: self)
        kulvar.scrollTo("races-card", above: 0.5)
        kulvar.attachScreenshot("races", to: self)
        kulvar.tap("add-race")
        kulvar.waitFor("race-title")
        kulvar.attachScreenshot("race-editor", to: self)
        kulvar.press(kulvar.app.buttons[isTurkish ? "Vazgeç" : "Cancel"].firstMatch)
        kulvar.open(.volume)
        kulvar.waitFor("volume-chart")
        kulvar.attachScreenshot("volume", to: self)
        kulvar.open(.compare)
        kulvar.waitFor("compare-chart")
        kulvar.attachScreenshot("compare", to: self)
        kulvar.open(.form)
        kulvar.waitFor("form-chart")
        kulvar.attachScreenshot("form", to: self)
        kulvar.open(.records)
        kulvar.waitFor("records-run")
        kulvar.attachScreenshot("records", to: self)
        kulvar.open(.activities)
        kulvar.choose(isTurkish ? "Takvim" : "Calendar")
        kulvar.waitFor("calendar-week")
        kulvar.attachScreenshot("calendar", to: self)
        kulvar.choose(isTurkish ? "Liste" : "List")
        kulvar.tap("sport-ride")
        kulvar.attachScreenshot("activities", to: self)
        let ride = NSPredicate(format: "identifier == 'activity-row' AND label CONTAINS 'Sella Ronda'")
        kulvar.press(kulvar.app.descendants(matching: .any).matching(ride).firstMatch)
        kulvar.waitFor("route-map")
        // The map gives no sign when its tiles are in.
        Thread.sleep(forTimeInterval: 6)
        kulvar.attachScreenshot("activity", to: self)
        kulvar.scrollTo("chart-heart-rate", above: 0.65)
        kulvar.attachScreenshot("charts", to: self)
        kulvar.scrollTo("power-curve", above: 0.4)
        kulvar.attachScreenshot("power", to: self)
        kulvar.scrollTo("laps", above: 0.6)
        kulvar.attachScreenshot("laps", to: self)
        kulvar.tap("lap-3")
        kulvar.waitFor("chosen-lap")
        kulvar.attachScreenshot("lap", to: self)
    }
}
