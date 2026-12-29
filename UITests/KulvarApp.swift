import XCTest

/// Drives the app the way a person does, and hides where Mac and iPhone differ.
@MainActor
struct KulvarApp {
    enum Start: String {
        /// The key screen, connected to the demo server.
        case keyScreen = "-demo-server"
        /// Straight into the demo account.
        case demo = "-demo"
    }

    /// The main sections. A phone keeps the four reports in one tab.
    enum Section: String {
        case overview, volume, compare, form, records, activities, settings
    }

    let app = XCUIApplication()

    /// Tests read English. Only the screenshots come in other languages.
    /// Without a language the app decides, as it does for people.
    init(_ start: Start, language: String? = "en", locale: String = "en_GB") {
        // Every flag needs a value: a Mac takes a stray argument for a document and opens no window.
        app.launchArguments = [start.rawValue, "YES", "-AppleLocale", locale]
        if let language { app.launchArguments += ["-AppleLanguages", "(\(language))"] }
        app.launch()
        #if os(macOS)
            app.activate()
        #endif
    }

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @discardableResult
    func waitFor(
        _ identifier: String, timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let element = element(identifier)
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(identifier) did not appear", file: file, line: line)
        return element
    }

    func tap(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        press(waitFor(identifier, file: file, line: line))
    }

    func press(_ element: XCUIElement) {
        #if os(macOS)
            element.click()
        #else
            element.tap()
        #endif
    }

    func open(_ section: Section, file: StaticString = #filePath, line: UInt = #line) {
        #if os(macOS)
            tap("nav-\(section)", file: file, line: line)
        #else
            let reports: [Section] = [.volume, .compare, .form, .records]
            let report = reports.firstIndex(of: section)
            let tab = report != nil ? 1 : [.overview: 0, .activities: 2, .settings: 3][section]!
            let button = app.tabBars.buttons.element(boundBy: tab)
            XCTAssertTrue(button.waitForExistence(timeout: 15), "no \(section) tab", file: file, line: line)
            button.tap()
            if let report {
                let segment = app.segmentedControls["report"].buttons.element(boundBy: report)
                XCTAssertTrue(segment.waitForExistence(timeout: 10), "no \(section) report", file: file, line: line)
                segment.tap()
            }
        #endif
    }

    /// Picks a segment of a segmented control. Macs expose these as radio buttons.
    func choose(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        #if os(macOS)
            let segment = app.radioButtons[title].firstMatch
        #else
            let segment = app.segmentedControls.buttons[title].firstMatch
        #endif
        XCTAssertTrue(segment.waitForExistence(timeout: 10), "no \(title) segment", file: file, line: line)
        press(segment)
    }

    func text(containing part: String) -> XCUIElement {
        let match = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", part, part)
        return app.staticTexts.matching(match).firstMatch
    }

    /// Scrolls until the top of an element is above `height`, a share of the window.
    func scrollTo(
        _ identifier: String, above height: Double = 0.85, file: StaticString = #filePath, line: UInt = #line
    ) {
        scrollTo(element(identifier), above: height, file: file, line: line)
    }

    func scrollTo(
        _ target: XCUIElement, above height: Double = 0.85, file: StaticString = #filePath, line: UInt = #line
    ) {
        // Existing is not enough: an element far below the screen exists too.
        let isInView = {
            guard target.exists else { return false }
            let (window, frame) = (app.windows.firstMatch.frame, target.frame)
            return !frame.isEmpty && frame.maxY > window.minY + 110 && frame.minY < window.minY + window.height * height
        }
        for _ in 0..<25 where !isInView() {
            #if os(macOS)
                app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -350)
            #else
                // Short and without momentum. It starts in the middle, so it also proves that charts let the page scroll.
                let start = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
                let end = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
                start.press(forDuration: 0.02, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)
            #endif
        }
        XCTAssertTrue(isInView(), "\(target) not found by scrolling", file: file, line: line)
    }

    func attachScreenshot(_ name: String, to test: XCTestCase) {
        #if os(macOS)
            let image = app.windows.firstMatch.screenshot()
        #else
            let image = XCUIScreen.main.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }
}
