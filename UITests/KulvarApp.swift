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

    /// The main sections. The reports share one of them, and the settings are apart.
    enum Section: String {
        case overview, activities, volume, compare, form, recovery, records, plan, settings
    }

    let app = XCUIApplication()

    /// Tests read English. Only the screenshots come in other languages.
    /// Without a language the app decides, as it does for people.
    init(_ start: Start, language: String? = "en", locale: String = "en_GB", more: [String] = []) {
        // Every flag needs a value: a Mac takes a stray argument for a document and opens no window.
        app.launchArguments = [start.rawValue, "YES", "-AppleLocale", locale]
        if let language { app.launchArguments += ["-AppleLanguages", "(\(language))"] }
        app.launchArguments += more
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

    /// Presses a spot, given as shares of an element.
    func press(_ element: XCUIElement, at spot: CGVector) {
        #if os(macOS)
            element.coordinate(withNormalizedOffset: spot).click()
        #else
            element.coordinate(withNormalizedOffset: spot).tap()
        #endif
    }

    func open(_ section: Section, file: StaticString = #filePath, line: UInt = #line) {
        if section == .settings { return tap("settings", file: file, line: line) }
        let reports: [Section] = [.volume, .compare, .form, .recovery]
        let report = reports.firstIndex(of: section)
        #if os(macOS)
            tap(report == nil ? "nav-\(section)" : "nav-analysis", file: file, line: line)
        #else
            let tab = report != nil ? 2 : [.overview: 0, .activities: 1, .records: 3, .plan: 4][section]!
            // An iPad has its tabs at the top, outside of any tab bar.
            let names = [["Overview", "Özet"], ["Activities", "Aktiviteler"], ["Analysis", "Analiz"], ["Records", "Rekorlar"], ["Plan"]]
            let button =
                UIDevice.current.userInterfaceIdiom == .pad
                ? app.buttons.matching(NSPredicate(format: "label IN %@", names[tab])).firstMatch
                : app.tabBars.buttons.element(boundBy: tab)
            XCTAssertTrue(button.waitForExistence(timeout: 15), "no \(section) tab", file: file, line: line)
            button.tap()
        #endif
        if let report {
            let segment = waitFor("report", file: file, line: line).buttons.element(boundBy: report)
            XCTAssertTrue(segment.waitForExistence(timeout: 10), "no \(section) report", file: file, line: line)
            press(segment)
        }
    }

    /// On an iPhone and iPad the settings lie over everything else. A Mac has a window for them.
    func closeSettings() {
        #if os(iOS)
            tap("settings-done")
        #endif
    }

    /// Leaves a page for the one before it.
    func back() {
        #if os(macOS)
            press(app.toolbars.buttons["Back"].firstMatch)
        #else
            app.navigationBars.buttons.firstMatch.tap()
        #endif
    }

    /// Turns a switch on or off. On a phone the row holds the switch itself.
    func flip(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let row = waitFor(identifier, file: file, line: line)
        let control = row.switches.firstMatch.exists ? row.switches.firstMatch : row
        #if os(iOS)
            let before = control.value as? String
            press(control)
            // A slow simulator can lose a touch.
            let changed = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in !control.exists || control.value as? String != before }, object: nil)
            if XCTWaiter().wait(for: [changed], timeout: 5) != .completed { press(control) }
        #else
            press(control)
        #endif
    }

    /// Picks one of a few choices that stand next to each other.
    func choose(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let choice = app.buttons[title].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 10), "no choice \(title)", file: file, line: line)
        press(choice)
    }

    /// Puts another card on the overview, and leaves the editor again.
    func addCard(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        openCustomize(file: file, line: line)
        scrollTo("add-\(name)", above: 0.9, file: file, line: line)
        tap("add-\(name)", file: file, line: line)
        waitFor("remove-\(name)", file: file, line: line)
        tap("overview-done", file: file, line: line)
    }

    func openCustomize(file: StaticString = #filePath, line: UInt = #line) {
        scrollTo("customize", above: 0.88, file: file, line: line)
        tap("customize", file: file, line: line)
        waitFor("overview-done", file: file, line: line)
    }

    /// Takes a card of the editor by its handle and lets go of it over another one further up.
    func dragCard(_ card: String, onto other: String, file: StaticString = #filePath, line: UInt = #line) {
        #if os(iOS)
            func handle(_ name: String) -> XCUIElement {
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder' AND label CONTAINS %@", name)).firstMatch
            }
            XCTAssertTrue(handle(card).waitForExistence(timeout: 5), "\(card) has no handle", file: file, line: line)
            // Again when it was let go too early, or never picked up: both happen on a slow simulator.
            for _ in 0..<3 where handle(card).frame.minY > handle(other).frame.minY {
                let end = handle(other).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
                // Held at the end until the list has made room.
                handle(card).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    .press(forDuration: 1, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 1)
            }
        #else
            app.staticTexts[card].firstMatch.click(forDuration: 0.3, thenDragTo: app.staticTexts[other].firstMatch)
        #endif
    }

    /// Opens a menu and takes one of its choices.
    func pick(_ choice: String, from menu: String) {
        tap(menu)
        #if os(macOS)
            press(app.menuItems[choice].firstMatch)
        #else
            press(app.buttons[choice].firstMatch)
        #endif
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
        #if os(iOS)
            // A finger on the keyboard moves nothing.
            let hasKeyboard = !isInView() && app.keyboards.firstMatch.exists
        #endif
        for _ in 0..<25 where !isInView() {
            #if os(macOS)
                app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -350)
            #else
                // Short and without momentum. It starts in the middle, so it also proves that charts let the page scroll.
                let low = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: hasKeyboard ? 0.55 : 0.65))
                let high = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: hasKeyboard ? 0.25 : 0.35))
                // Closing a sheet or the keyboard can leave it above the screen.
                let isAbove = target.exists && !target.frame.isEmpty && target.frame.maxY <= app.windows.firstMatch.frame.minY + 110
                let (start, end) = isAbove ? (high, low) : (low, high)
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
