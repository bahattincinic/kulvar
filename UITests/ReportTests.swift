import XCTest

/// The charts and tables that add training up.
@MainActor
final class ReportTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testVolumeByMonthForOneSport() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.volume)
        kulvar.waitFor("volume-chart")
        kulvar.pick("Month", from: "granularity")
        kulvar.tap("metric-distance")
        XCTAssertTrue(kulvar.element("metric-distance").isSelected)
        kulvar.tap("sport-run")
        XCTAssertTrue(kulvar.element("sport-run").isSelected)
        XCTAssertTrue(kulvar.text(containing: "An average month").waitForExistence(timeout: 5))
        kulvar.attachScreenshot("volume", to: self)
        kulvar.scrollTo("volume-table", above: 0.6)
        kulvar.attachScreenshot("volume-table", to: self)
        // A month opens what was done in it.
        kulvar.press(kulvar.element("volume-row"))
        kulvar.choose("List")  // the last choice is remembered between launches
        kulvar.waitFor("activity-row")
    }

    /// Garmin, Health and Polar all know yoga, but most people have none, and so see no filter for it.
    func testASportGivenUpLongAgoSaysWhenItWasLast() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.volume)
        kulvar.waitFor("volume-chart")
        XCTAssertFalse(kulvar.element("sport-pilates").exists)
        let yoga = kulvar.waitFor("sport-yoga")
        #if os(iOS)
            for _ in 0..<4 where yoga.frame.maxX > kulvar.app.windows.firstMatch.frame.maxX - 8 {
                kulvar.element("sport-ride").swipeLeft()
            }
        #endif
        kulvar.press(yoga)
        kulvar.waitFor("volume-empty")
        kulvar.attachScreenshot("volume-empty", to: self)
        kulvar.press(kulvar.app.buttons["Open it"].firstMatch)
        kulvar.waitFor("summary")
    }

    func testComparingMonthsAndYears() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.compare)
        kulvar.waitFor("compare-chart")
        XCTAssertTrue(kulvar.text(containing: "Same number of days").exists || kulvar.element("compare-table").exists)
        kulvar.pick("Month", from: "granularity")
        kulvar.tap("metric-elevation")
        kulvar.attachScreenshot("compare", to: self)
        kulvar.waitFor("compare-chart")
        kulvar.scrollTo("compare-table")
    }

    #if os(iOS)
        func testAYearIsSharedAsAPicture() {
            let kulvar = KulvarApp(.demo)
            kulvar.waitFor("week-card")
            kulvar.open(.volume)
            kulvar.tap("share-recap")
            let picture = kulvar.waitFor("share-card")
            kulvar.press(kulvar.app.buttons["Year"].firstMatch)
            let period = kulvar.waitFor("recap-period").label
            XCTAssertTrue(picture.label.contains(period), "the picture is not about \(period): \(picture.label)")
            kulvar.tap("recap-previous")
            XCTAssertNotEqual(kulvar.waitFor("recap-period").label, period)
            let chart = kulvar.element("recap-chart")
            let before = chart.isSelected
            kulvar.tap("recap-chart")
            XCTAssertNotEqual(chart.isSelected, before)
            kulvar.tap("share-send")
            XCTAssertTrue(kulvar.app.otherElements["ActivityListView"].waitForExistence(timeout: 15), "no share sheet")
        }
    #endif
}
