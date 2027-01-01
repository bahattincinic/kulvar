#if os(iOS)
    import XCTest

    /// Looks for Kulvar's actions in the Shortcuts app. Only this shows that the system knows them.
    @MainActor
    final class ShortcutTests: XCTestCase {
        private let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")

        override func setUp() { continueAfterFailure = false }

        func testShortcutsOffersKulvarsActions() throws {
            try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "Shortcuts is laid out differently there, and knows the same actions")
            let kulvar = KulvarApp(.demo)
            kulvar.waitFor("week-card")
            shortcuts.launch()
            for name in ["Continue", "Not Now"] where shortcuts.buttons[name].waitForExistence(timeout: 3) { shortcuts.buttons[name].tap() }
            // A new shortcut, whose search lists the actions of every app.
            let add = shortcuts.buttons.matching(NSPredicate(format: "label IN {'Create Shortcut', 'New Shortcut', 'Add'}")).firstMatch
            if add.waitForExistence(timeout: 10) { add.tap() }
            // iOS 27 first asks for a description; the actions are behind Edit.
            let edit = shortcuts.buttons.matching(NSPredicate(format: "label IN {'Edit', 'Editor'}")).firstMatch
            if edit.waitForExistence(timeout: 5) { edit.tap() }
            Thread.sleep(forTimeInterval: 2)
            keepScreen("new")
            let search = shortcuts.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "no search for actions")
            search.tap()
            search.typeText("Next Race")
            let action = shortcuts.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Get Next Race' OR label == 'Next Race'")).firstMatch
            let isThere = action.waitForExistence(timeout: 20)
            keepScreen("search")
            XCTAssertTrue(isThere, "Shortcuts does not know Kulvar")
        }

        private func keepScreen(_ name: String) {
            let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            picture.name = name
            picture.lifetime = .keepAlways
            add(picture)
            let tree = XCTAttachment(string: shortcuts.debugDescription)
            tree.name = name + "-tree"
            tree.lifetime = .keepAlways
            add(tree)
        }
    }
#endif
