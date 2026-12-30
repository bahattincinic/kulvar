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

    func testDemoDataNeedsNoKey() {
        let kulvar = KulvarApp(.keyScreen)
        kulvar.tap("try-demo")
        kulvar.waitFor("week-card")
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
            let kulvar = KulvarApp(.keyScreen)
            let field = kulvar.waitFor("key-field")
            kulvar.press(field)
            field.typeText("right-key")
            kulvar.tap("connect")
            kulvar.waitFor("week-card", timeout: 30)
            kulvar.open(.settings)
            kulvar.scrollTo("switch-to-health", above: 0.9)
            kulvar.tap("switch-to-health")
            kulvar.press(kulvar.app.buttons["Switch and delete Garmin data"].firstMatch)
            kulvar.waitFor("week-card", timeout: 30)
            kulvar.open(.settings)
            kulvar.scrollTo("disconnect", above: 0.9)
            XCTAssertTrue(kulvar.app.staticTexts["Apple Health"].firstMatch.exists)
            XCTAssertFalse(kulvar.element("switch-to-health").exists)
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
}
