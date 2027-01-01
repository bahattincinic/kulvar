import XCTest

/// Getting in and out: the key, the first sync, disconnecting.
@MainActor
final class ConnectionTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testAWrongKeyIsExplainedAndTheRightOneSyncs() {
        let kulvar = KulvarApp(.keyScreen)
        let field = kulvar.waitFor("key-field")
        kulvar.press(field)
        field.typeText("wrong-key")
        kulvar.tap("connect")
        kulvar.waitFor("key-error")

        kulvar.press(field)
        // A secure field is replaced as a whole when typing starts again on iPhone, not on a Mac.
        #if os(macOS)
            field.typeKey("a", modifierFlags: .command)
        #endif
        field.typeText("right-key")
        kulvar.tap("connect")
        kulvar.waitFor("week-card")
        kulvar.waitFor("sports-card")
    }

    /// Polar's own permission page is left out: the invented Polar has already said yes.
    func testPolarIsSetUpWithAClientOfOnesOwn() {
        let kulvar = KulvarApp(.keyScreen)
        kulvar.scrollTo("set-up-polar", above: 0.95)
        kulvar.attachScreenshot("sources", to: self)
        kulvar.tap("set-up-polar")
        let secret = kulvar.waitFor("polar-secret")
        kulvar.attachScreenshot("polar-setup", to: self)
        type("my-client", into: kulvar.element("polar-id"), kulvar)
        type("wrong-key\n", into: secret, kulvar)
        kulvar.scrollTo("connect-polar", above: 0.95)
        kulvar.tap("connect-polar")
        kulvar.waitFor("polar-error")
        kulvar.press(secret)
        #if os(macOS)
            secret.typeKey("a", modifierFlags: .command)
        #else
            secret.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "wrong-key".count))
        #endif
        secret.typeText("right-key\n")
        kulvar.tap("connect-polar")
        kulvar.waitFor("week-card", timeout: 30)
        kulvar.open(.records)
        kulvar.waitFor("records-ride", timeout: 60)
        kulvar.open(.settings)
        kulvar.scrollTo("disconnect", above: 0.9)
        XCTAssertTrue(kulvar.app.staticTexts["Polar"].firstMatch.exists)
    }

    private func type(_ text: String, into field: XCUIElement, _ kulvar: KulvarApp) {
        kulvar.press(field)
        field.typeText(text)
    }

    /// Nothing is given up before the new source has answered, and the way back is there too.
    func testSettingsSwitchFromGarminToPolarAndBack() {
        let kulvar = connectedToGarmin()
        openSwitch("polar", in: kulvar)
        type("my-client", into: kulvar.waitFor("polar-id"), kulvar)
        type("wrong-key\n", into: kulvar.element("polar-secret"), kulvar)
        kulvar.scrollTo("replacement-note", above: 0.9)
        kulvar.attachScreenshot("switch-to-polar", to: self)
        kulvar.tap("connect-polar")
        kulvar.waitFor("polar-error")
        kulvar.choose("Cancel")
        assertSource("Garmin", offers: ["polar"], in: kulvar, not: "garmin")

        openSwitch("polar", in: kulvar, isOpen: true)
        type("my-client", into: kulvar.waitFor("polar-id"), kulvar)
        type("right-key\n", into: kulvar.element("polar-secret"), kulvar)
        kulvar.scrollTo("connect-polar", above: 0.95)
        kulvar.tap("connect-polar")
        kulvar.waitFor("week-card", timeout: 30)
        assertSource("Polar", offers: ["garmin"], in: kulvar, not: "polar")

        openSwitch("garmin", in: kulvar, isOpen: true)
        type("right-key", into: kulvar.waitFor("key-field"), kulvar)
        kulvar.attachScreenshot("switch-to-garmin", to: self)
        kulvar.tap("connect")
        kulvar.waitFor("week-card", timeout: 30)
        assertSource("Garmin", offers: ["polar"], in: kulvar, not: "garmin")
    }

    /// Polar was connected for the training only, so recovery has to be allowed there first.
    func testPolarIsAskedAgainForRecovery() {
        let kulvar = KulvarApp(.keyScreen)
        kulvar.scrollTo("set-up-polar", above: 0.95)
        kulvar.tap("set-up-polar")
        type("my-client", into: kulvar.waitFor("polar-id"), kulvar)
        type("right-key\n", into: kulvar.element("polar-secret"), kulvar)
        kulvar.scrollTo("connect-polar", above: 0.95)
        kulvar.tap("connect-polar")
        kulvar.waitFor("week-card", timeout: 30)
        openTrainingSettings(kulvar)
        kulvar.scrollTo("shows-recovery", above: 0.5)
        kulvar.flip("shows-recovery")
        // Polar is asked first, so the button takes a moment. Scrolling before that would go past it.
        kulvar.waitFor("allow-polar", timeout: 30)
        kulvar.scrollTo("allow-polar", above: 0.8)
        kulvar.attachScreenshot("polar-permission", to: self)
        kulvar.tap("allow-polar")
        XCTAssertTrue(kulvar.element("allow-polar").waitForNonExistence(timeout: 20))
        kulvar.closeSettings()
        kulvar.open(.recovery)
        kulvar.waitFor("recovery-sleep", timeout: 20)
    }

    private func connectedToGarmin() -> KulvarApp {
        let kulvar = KulvarApp(.keyScreen)
        type("right-key", into: kulvar.waitFor("key-field"), kulvar)
        kulvar.tap("connect")
        kulvar.waitFor("week-card", timeout: 30)
        return kulvar
    }

    private func openSwitch(_ source: String, in kulvar: KulvarApp, isOpen: Bool = false) {
        if !isOpen { openTrainingSettings(kulvar) }
        kulvar.scrollTo("switch-to-\(source)", above: 0.9)
        kulvar.tap("switch-to-\(source)")
    }

    private func openTrainingSettings(_ kulvar: KulvarApp) {
        kulvar.open(.settings)
        #if os(macOS)
            kulvar.tap("settings-training")
        #endif
    }

    private func assertSource(_ name: String, offers: [String], in kulvar: KulvarApp, not own: String) {
        if !kulvar.element("disconnect").exists { openTrainingSettings(kulvar) }
        kulvar.scrollTo("switch-to-\(offers[0])", above: 0.9)
        XCTAssertTrue(kulvar.app.staticTexts[name].firstMatch.exists, "the source is not \(name)")
        for other in offers { XCTAssertTrue(kulvar.element("switch-to-\(other)").exists, "no way to \(other)") }
        XCTAssertFalse(kulvar.element("switch-to-\(own)").exists)
    }

    func testDemoDataNeedsNoKey() {
        let kulvar = KulvarApp(.keyScreen)
        kulvar.tap("try-demo")
        kulvar.waitFor("week-card", timeout: 30)
        kulvar.waitFor("synced", timeout: 30)
        kulvar.tap("synced")
        kulvar.waitFor("sync")
    }

    #if os(iOS)
        /// The permission itself belongs to iOS, so an invented Apple Health stands in for the real one.
        func testAppleHealthNeedsNoKey() {
            let kulvar = KulvarApp(.keyScreen)
            kulvar.tap("connect-health")
            kulvar.waitFor("week-card", timeout: 30)
            kulvar.open(.records)
            kulvar.waitFor("records-run", timeout: 30)
            kulvar.open(.settings)
            kulvar.scrollTo("disconnect", above: 0.9)
            XCTAssertTrue(kulvar.app.staticTexts["Apple Health"].firstMatch.exists)
            kulvar.scrollTo("privacy-policy", above: 0.95)
            // Back up, or the next button is under the title bar.
            kulvar.app.swipeDown()
            kulvar.tap("disconnect")
            kulvar.press(kulvar.app.buttons["Disconnect and delete"].firstMatch)
            kulvar.waitFor("connect-health")
        }

        func testSettingsSwitchFromGarminToAppleHealth() {
            let kulvar = connectedToGarmin()
            openSwitch("health", in: kulvar)
            kulvar.press(kulvar.app.buttons["Switch and delete activities"].firstMatch)
            kulvar.waitFor("week-card", timeout: 30)
            assertSource("Apple Health", offers: ["garmin", "polar"], in: kulvar, not: "health")
        }

        func testDisconnectingReturnsToTheKeyScreen() {
            let kulvar = KulvarApp(.demo)
            kulvar.waitFor("week-card")
            kulvar.open(.settings)
            kulvar.scrollTo("disconnect", above: 0.9)
            kulvar.tap("disconnect")
            kulvar.press(kulvar.app.buttons["Disconnect and delete"].firstMatch)
            kulvar.waitFor("key-field")
        }

        func testTheLanguageCanBeChangedInSettings() {
            pickLanguage("Türkçe")
            var kulvar = KulvarApp(.demo, language: nil)
            XCTAssertTrue(kulvar.app.buttons["Özet"].firstMatch.waitForExistence(timeout: 15))
            pickLanguage("English")
            kulvar = KulvarApp(.demo, language: nil)
            XCTAssertTrue(kulvar.app.buttons["Overview"].firstMatch.waitForExistence(timeout: 15))
            pickLanguage("Same as the system")
        }

        private func pickLanguage(_ name: String) {
            let kulvar = KulvarApp(.demo)
            kulvar.open(.settings)
            kulvar.tap("language")
            kulvar.press(kulvar.app.buttons[name].firstMatch)
            kulvar.waitFor("language-note")
            kulvar.app.terminate()
        }
    #endif

    func testSyncingIsTurnedOnAndEverythingIsExported() {
        let kulvar = KulvarApp(.demo, more: ["-demo-cloud", "YES"])
        kulvar.waitFor("week-card")
        kulvar.open(.settings)
        #if os(macOS)
            kulvar.tap("settings-backup")
        #endif
        kulvar.scrollTo("cloud-sync", above: 0.8)
        XCTAssertFalse(kulvar.element("cloud-status").exists, "it is off until someone wants it")
        kulvar.flip("cloud-sync")
        XCTAssertTrue(kulvar.text(containing: "Up to date").waitForExistence(timeout: 15))
        kulvar.scrollTo("import-data", above: 0.9)
        kulvar.attachScreenshot("cloud-and-export", to: self)
        #if os(iOS)
            kulvar.tap("export-data")
            // The system's sheet, with the name of the file on it.
            XCTAssertTrue(kulvar.app.otherElements["ActivityListView"].waitForExistence(timeout: 30))
            kulvar.attachScreenshot("export", to: self)
        #endif
    }
}
