#if os(iOS)
    import XCTest

    /// Adds a widget to the Home Screen the way a person does. This is the only way to see that the system loads the
    /// widgets, that they can read what the app saved, and that they open the right screen.
    @MainActor
    final class WidgetTests: XCTestCase {
        private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        private var widget: XCUIElement {
            home.icons.matching(NSPredicate(format: "label == 'Kulvar' AND value == 'Widget'")).firstMatch
        }

        override func setUp() { continueAfterFailure = false }

        func testAWidgetShowsTheTrainingAndOpensItsScreen() {
            let kulvar = KulvarApp(.demo)
            kulvar.waitFor("week-card")
            XCUIDevice.shared.press(.home)
            addFormWidget()

            let figure = widget.staticTexts.matching(NSPredicate(format: "label MATCHES '[+-]?[0-9]+'")).firstMatch
            XCTAssertTrue(figure.waitForExistence(timeout: 20), "the widget shows no form")
            let form = figure.label
            let picture = XCTAttachment(screenshot: widget.screenshot())
            picture.name = "widget"
            picture.lifetime = .keepAlways
            add(picture)

            widget.tap()
            kulvar.waitFor("form-chart")
            let headline = kulvar.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", form)).firstMatch
            XCTAssertTrue(headline.waitForExistence(timeout: 10), "the app does not show \(form)")

            XCUIDevice.shared.press(.home)
            removeWidget()
        }

        private func addFormWidget() {
            // The empty part of the Home Screen, below the icons.
            let space = home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
            XCTAssertTrue(home.icons["Kulvar"].firstMatch.waitForExistence(timeout: 10))
            space.press(forDuration: 2)
            tap(home.buttons["Edit"])
            tap(home.buttons["Add Widget"])
            tap(home.searchFields)
            home.typeText("Kulvar")
            tap(home.cells.matching(identifier: "Kulvar"))
            // Named in the language Kulvar was last set to, which another test changes.
            let first = home.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kulvar, '")).firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 20), "Kulvar has no widgets in the gallery")
            // The gallery starts with both sizes of the week.
            let form = home.buttons["Kulvar, Form"].firstMatch
            for _ in 0..<4 where !(form.exists && form.isHittable) { home.swipeLeft() }
            tap(home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")))
            tap(home.buttons["Done"])
        }

        private func removeWidget() {
            XCTAssertTrue(widget.waitForExistence(timeout: 10))
            widget.press(forDuration: 1.5)
            tap(home.buttons["Remove Widget"])
            tap(home.alerts.buttons["Remove"])
        }

        private func tap(_ query: XCUIElementQuery, file: StaticString = #filePath, line: UInt = #line) {
            tap(query.firstMatch, file: file, line: line)
        }

        private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertTrue(element.waitForExistence(timeout: 15), "\(element) did not appear", file: file, line: line)
            element.tap()
        }
    }
#endif
