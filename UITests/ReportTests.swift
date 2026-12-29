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
        kulvar.choose("Month")
        kulvar.choose("Distance")
        kulvar.tap("sport-run")
        XCTAssertTrue(kulvar.element("sport-run").isSelected)
        XCTAssertTrue(kulvar.text(containing: "in an average month").waitForExistence(timeout: 5))
        kulvar.scrollTo("volume-table")
    }

    func testComparingMonthsAndYears() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.compare)
        kulvar.waitFor("compare-chart")
        XCTAssertTrue(kulvar.text(containing: "Same number of days").exists || kulvar.element("compare-table").exists)
        kulvar.choose("Month")
        kulvar.choose("Climb")
        kulvar.waitFor("compare-chart")
        kulvar.scrollTo("compare-table")
    }
}
