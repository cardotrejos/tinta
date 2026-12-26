import XCTest

@MainActor
final class StudioTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    private func item(_ key: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: key).firstMatch
    }

    private func activate(_ view: XCUIElement) {
        XCTAssertTrue(view.waitForExistence(timeout: 8), "Control unavailable")
        #if os(macOS)
        view.click()
        #else
        view.tap()
        #endif
    }

    private func capture(_ app: XCUIApplication, name: String) async throws {
        try await Task.sleep(for: .milliseconds(800))
        #if os(macOS)
        let image = app.windows.firstMatch.screenshot()
        #else
        let image = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func edit(_ name: String,_ app: XCUIApplication) {
        #if os(macOS)
        activate(item("editor-" + name, app))
        #else
        let titles = ["focus":"Focus", "almanac":"Almanac", "note":"Note", "photo":"Photo"]
        activate(app.buttons.matching(NSPredicate(format: "label == %@", titles[name]!)).firstMatch)
        #endif
    }

    func testWorkspace() async throws {
        #if os(iOS)
        let device = XCUIDevice.shared
        let original = device.appearance
        defer { device.appearance = original }
        device.appearance = .light
        XCTAssertEqual(device.appearance, .light)
        #endif
        let app = launch()
        XCTAssertTrue(item("next-print",app).waitForExistence(timeout: 15))
        try await capture(app, name: "Almanac")
        activate(item("next-print", app))
        try await capture(app, name: "Print")
        activate(item("previous-print", app))
        edit("focus", app)
        try await capture(app, name: "Focus")
        activate(item("play-preview", app))
        activate(item("check-0", app))
        try await capture(app, name: "Preview")
        edit("note", app)
        try await capture(app, name: "Note")
        edit("photo", app)
        try await capture(app, name: "Photo")
        edit("almanac", app)
        activate(item("send-page", app))
        XCTAssertTrue(item("search", app).waitForExistence(timeout: 8))
        try await capture(app, name: "Bluetooth")
        activate(app.buttons["Close"].firstMatch)
    }

    #if os(iOS)
    func testDarkWorkspace() async throws {
        let device = XCUIDevice.shared
        let original = device.appearance
        defer { device.appearance = original }
        device.appearance = .dark
        XCTAssertEqual(device.appearance, .dark)
        let app = launch()
        XCTAssertTrue(item("next-print", app).waitForExistence(timeout: 15))
        try await capture(app, name: "AlmanacDark")
        edit("focus", app)
        XCTAssertTrue(item("play-preview", app).waitForExistence(timeout: 8))
        try await capture(app, name: "FocusDark")
        edit("almanac", app)
        activate(item("send-page", app))
        XCTAssertTrue(item("search", app).waitForExistence(timeout: 8))
        try await capture(app, name: "BluetoothDark")
        activate(app.buttons["Close"].firstMatch)
    }

    func testSelectBlock() async throws {
        let app = launch(["--focus"])
        let first = item("minutes-25", app)
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        if !first.isHittable { app.swipeUp() }
        XCTAssertTrue(first.isSelected)
        for minutes in [15, 45, 25] {
            let choice = item("minutes-\(minutes)", app)
            activate(choice)
            XCTAssertTrue(choice.isSelected)
            if minutes != 25 { XCTAssertFalse(first.isSelected) }
            if minutes == 15 { try await capture(app, name: "Fifteen") }
        }
    }

    func testCanvasAndTypeSize() async throws {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        let paper = item("paper", app)
        XCTAssertTrue(paper.waitForExistence(timeout: 16))
        let edition = item("edition", app)
        XCTAssertTrue(edition.waitForExistence(timeout: 6))
        let first = edition.label
        paper.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.46)).tap()
        let changed = NSPredicate(format: "label != %@", first)
        let turn = XCTNSPredicateExpectation(predicate: changed, object: edition)
        await fulfillment(of: [turn], timeout: 6)
        try await capture(app, name: "LargeType")
        edit("focus", app)
        try await capture(app, name: "FocusLarge")
        activate(item("instructions", app))
        try await capture(app, name: "Guide")
        activate(app.buttons["Done"].firstMatch)
    }
    #endif

    #if os(macOS)
    // Explicit hardware test. Only reads the display and never starts a radio session.
    func testReadUSBWhenPresent() async throws {
        let app = launch(["--use-usb"])
        let read = item("read-device", app)
        XCTAssertTrue(read.waitForExistence(timeout: 12))
        if !read.isEnabled { throw XCTSkip("No NOTE4C with a local backup.") }
        activate(read)
        let back = item("return-draft", app)
        XCTAssertTrue(back.waitForExistence(timeout: 55))
        try await capture(app, name: "Readback")
        activate(back)
    }
    #endif
}
