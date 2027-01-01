import XCTest

/// Recovery and weight, which are off until someone wants them.
@MainActor
final class BodyTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testRecoveryIsTurnedOnAndOffInTheSettings() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.volume)
        XCTAssertEqual(kulvar.waitFor("report").buttons.count, 3, "it is off until someone wants it")
        kulvar.open(.settings)
        kulvar.scrollTo("shows-recovery", above: 0.8)
        kulvar.flip("shows-recovery")
        kulvar.attachScreenshot("body-settings", to: self)
        kulvar.closeSettings()
        kulvar.open(.overview)
        kulvar.scrollTo("recovery-card", above: 0.8)
        kulvar.attachScreenshot("recovery-card", to: self)
        kulvar.tap("recovery-card")
        kulvar.waitFor("recovery-finding")
        kulvar.attachScreenshot("recovery", to: self)
        for region in ["recovery-sleep", "recovery-steps", "recovery-load"] { kulvar.scrollTo(region) }
        kulvar.attachScreenshot("recovery-end", to: self)

        kulvar.open(.settings)
        kulvar.scrollTo("shows-recovery", above: 0.8)
        kulvar.flip("shows-recovery")
        kulvar.closeSettings()
        kulvar.open(.overview)
        kulvar.waitFor("week-card")
        XCTAssertFalse(kulvar.element("recovery-card").exists)
        kulvar.open(.volume)
        XCTAssertEqual(kulvar.waitFor("report").buttons.count, 3)
    }

    #if os(iOS)
        /// The training stays with Garmin while the steps come from Apple Health.
        func testStepsAreTakenFromAppleHealth() {
            let kulvar = KulvarApp(.demo, more: ["-demo-body", "YES"])
            kulvar.waitFor("week-card")
            kulvar.open(.settings)
            kulvar.scrollTo("place-steps", above: 0.8)
            kulvar.tap("place-steps")
            kulvar.app.buttons["Apple Health"].firstMatch.tap()
            XCTAssertTrue(kulvar.element("place-steps").label.contains("Apple Health") || "\(kulvar.element("place-steps").value ?? "")".contains("Apple Health"))
            kulvar.attachScreenshot("places", to: self)
            XCTAssertFalse(kulvar.element("nothing-in-health").waitForExistence(timeout: 3))
            kulvar.closeSettings()
            kulvar.open(.recovery)
            kulvar.waitFor("recovery-sleep")
            kulvar.scrollTo("recovery-steps")
        }
    #endif

    func testAGoalAndAWeightAreEntered() {
        let kulvar = KulvarApp(.demo)
        kulvar.waitFor("week-card")
        kulvar.open(.plan)
        kulvar.tap("plan-goals")
        kulvar.scrollTo("set-weight-goal", above: 0.85)
        kulvar.tap("set-weight-goal")
        type("80", into: "goal-start", kulvar)
        type("76", into: "goal-target", kulvar)
        kulvar.attachScreenshot("weight-goal", to: self)
        kulvar.tap("save-weight-goal")
        kulvar.scrollTo("weight-lane", above: 0.85)
        kulvar.tap("weight-lane")
        kulvar.waitFor("weight-summary")
        kulvar.tap("add-weight")
        type("79", into: "weight-value", kulvar)
        kulvar.tap("save-weight")
        XCTAssertTrue(kulvar.element("save-weight").waitForNonExistence(timeout: 5))
        kulvar.scrollTo("weight-entries", above: 0.9)
        kulvar.attachScreenshot("weight", to: self)
        let entry = kulvar.element("weight-entry")
        XCTAssertTrue(entry.label.contains("79"), entry.label)
        kulvar.press(entry)
        kulvar.tap("delete-weight")
        XCTAssertTrue(kulvar.element("delete-weight").waitForNonExistence(timeout: 5))
    }

    /// How it looks with half a year of it, in the language with the longer words.
    func testRecoveryAndWeightInTurkish() {
        let kulvar = KulvarApp(.demo, language: "tr", locale: "tr_TR", more: ["-demo-body", "YES", "-appearance", "dark"])
        kulvar.waitFor("week-card")
        kulvar.open(.recovery)
        kulvar.waitFor("recovery-sleep")
        kulvar.attachScreenshot("tr-recovery", to: self)
        kulvar.open(.plan)
        kulvar.scrollTo("weight-lane", above: 0.85)
        kulvar.attachScreenshot("tr-plan", to: self)
        kulvar.tap("weight-lane")
        kulvar.waitFor("weight-chart")
        kulvar.attachScreenshot("tr-weight", to: self)
    }

    private func type(_ text: String, into identifier: String, _ kulvar: KulvarApp) {
        let field = kulvar.waitFor(identifier)
        kulvar.press(field)
        field.typeText(text)
    }
}
