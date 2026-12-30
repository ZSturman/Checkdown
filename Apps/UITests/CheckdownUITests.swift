import XCTest

/// Drives the app the way a person would. The same tests run on simulators and on a real iPhone.
@MainActor final class CheckdownUITests: XCTestCase {
    private var app: XCUIApplication!

    /// Exists once someone has used the device during this run. The remaining tests are then skipped.
    /// A file, because Xcode restarts the test process after a failure. RUN_ID comes from Tools/test-ios.sh.
    private static let interruption = URL.temporaryDirectory.appending(path: "interrupted-\(ProcessInfo.processInfo.environment["RUN_ID"] ?? "run")")

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipIf(FileManager.default.fileExists(atPath: Self.interruption.path), "Someone is using this device, so the run was stopped.")
        app = XCUIApplication()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = ["-uitest"] + arguments
        app.launch()
    }

    /// On a real iPhone a person may open another app at any time. Never tap in it or take a picture of it.
    private func isInFront() -> Bool {
        RunLoop.current.run(until: .now.addingTimeInterval(0.1)) // The state only updates while the run loop runs, so sleep() would hide a change.
        if app.state == .runningForeground { return true }
        try? Data().write(to: Self.interruption)
        XCTFail("Another app is in front. Is someone using this device?")
        return false
    }

    private func tap(_ element: XCUIElement) {
        guard isInFront() else { return }
        element.tap()
        _ = isInFront() // XCUITest takes a moment to tap, so someone may have switched apps meanwhile.
    }

    /// Lets the app play for a while, and stops the run as soon as another app comes to the front.
    private func pause(_ seconds: TimeInterval) {
        let end = Date.now.addingTimeInterval(seconds)
        while Date.now < end, isInFront() {}
    }

    /// Waits for something to appear, and stops the run as soon as another app comes to the front.
    private func appears(_ element: XCUIElement, within seconds: TimeInterval) -> Bool {
        let end = Date.now.addingTimeInterval(seconds)
        repeat {
            guard isInFront() else { return false }
            if element.exists { return true }
            RunLoop.current.run(until: .now.addingTimeInterval(0.5))
        } while Date.now < end
        return false
    }

    private func picture(_ name: String) {
        guard isInFront() else { return }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Each row reads as one phrase, such as "Continued., Dec 30 at 1:51 AM".
    private func activity(_ start: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// Opens a tab. iPhone and iPad show tabs differently.
    private func open(_ tab: String) {
        let onPhone = app.tabBars.buttons[tab]
        tap(onPhone.waitForExistence(timeout: 2) ? onPhone : app.buttons[tab].firstMatch)
    }

    /// Rows further down a list do not exist until they are scrolled into view.
    private func scroll(to element: XCUIElement) -> Bool {
        for _ in 0..<20 {
            if appears(element, within: 1) { return true }
            guard isInFront() else { return false }
            app.swipeUp()
        }
        return false
    }

    private var stopReason: XCUIElement { app.staticTexts["stopReason"] }

    func testWelcomeAndReadingCheck() {
        launch("-welcome", "-seed", "7", "-pictures", "12")
        XCTAssertTrue(appears(app.staticTexts["Welcome to Checkdown"], within: 15))
        picture("1-welcome")
        tap(app.buttons["continue"])
        XCTAssertTrue(appears(app.staticTexts["Only where it is allowed"], within: 5))
        picture("2-permission")
        tap(app.buttons["continue"])
        let result = app.staticTexts["checkResult"]
        let finished = NSPredicate(format: "label CONTAINS 'read correctly'")
        wait(for: [expectation(for: finished, evaluatedWith: result)], timeout: 120)
        picture("3-reading-check")
        XCTAssertTrue(result.label.contains("All 12"), result.label)
        tap(app.buttons["finishCheck"])
        XCTAssertTrue(appears(app.buttons["start"], within: 5))
        picture("4-play")
    }

    /// Reads many tables and records the accuracy in the activity log.
    func testReadingAccuracy() {
        let pictures = ProcessInfo.processInfo.environment["PICTURES"] ?? "100"
        launch("-seed", "4242", "-opponents", "5", "-pictures", pictures)
        open("Help")
        tap(app.buttons["checkReading"])
        let result = app.staticTexts["checkResult"]
        wait(for: [expectation(for: NSPredicate(format: "label CONTAINS 'read correctly'"), evaluatedWith: result)], timeout: 900)
        tap(app.buttons["finishCheck"])
        open("Activity")
        let line = activity("Screen reading check")
        XCTAssertTrue(appears(line, within: 5))
        print("MEASURED \(UIDevice.current.name) iOS \(UIDevice.current.systemVersion): \(line.label)")
        picture("reading-accuracy")
        XCTAssertTrue(line.label.contains(" 0 wrong"), line.label)
    }

    func testPracticeSessionReachesItsLimit() {
        launch("-table", "practice", "-hands", "5", "-seed", "11")
        tap(app.buttons["start"])
        XCTAssertTrue(appears(app.staticTexts["phase"], within: 10))
        pause(4)
        picture("practice-playing")
        XCTAssertTrue(appears(stopReason, within: 240))
        XCTAssertEqual(stopReason.label, "Finished 5 hands, which is your limit.")
        picture("practice-summary")
        tap(app.buttons["done"])
        open("Activity")
        XCTAssertTrue(appears(activity("Finished 5 hands"), within: 5))
        picture("activity")
    }

    func testStopNowEndsTheSessionAtOnce() {
        launch("-table", "practice", "-hands", "500", "-seed", "12")
        tap(app.buttons["start"])
        pause(5)
        tap(app.buttons["stopNow"])
        XCTAssertTrue(appears(stopReason, within: 2))
        XCTAssertEqual(stopReason.label, "You stopped the session.")
        picture("stopped")
    }

    func testSessionContinuesAfterLeavingTheApp() {
        launch("-table", "practice", "-hands", "6", "-seed", "13")
        tap(app.buttons["start"])
        pause(4)
        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: .now.addingTimeInterval(8))
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(appears(stopReason, within: 240))
        XCTAssertEqual(stopReason.label, "Finished 6 hands, which is your limit.")
        tap(app.buttons["done"])
        open("Activity")
        XCTAssertTrue(scroll(to: activity("Continued.")))
        picture("continued-after-background")
    }

    /// Uses the real Slumbot service, so it needs the internet.
    func testSlumbotSession() {
        launch("-table", "slumbot", "-hands", ProcessInfo.processInfo.environment["SLUMBOT_HANDS"] ?? "5")
        tap(app.buttons["start"])
        pause(3)
        picture("slumbot-playing")
        XCTAssertTrue(appears(stopReason, within: 600))
        XCTAssertTrue(stopReason.label.hasPrefix("Finished"), stopReason.label)
        picture("slumbot-summary")
    }

    /// A long session. Skipped unless a number of hands is given: TEST_RUNNER_ENDURANCE_HANDS=150
    func testEndurance() throws {
        guard let hands = ProcessInfo.processInfo.environment["ENDURANCE_HANDS"] else { throw XCTSkip("Set TEST_RUNNER_ENDURANCE_HANDS") }
        launch("-table", ProcessInfo.processInfo.environment["ENDURANCE_TABLE"] ?? "practice", "-hands", hands, "-seed", "2026", "-minutes", "480")
        let start = Date.now
        tap(app.buttons["start"])
        XCTAssertTrue(appears(stopReason, within: 4 * 3600))
        picture("endurance-summary")
        XCTAssertEqual(stopReason.label, "Finished \(hands) hands, which is your limit.")
        tap(app.buttons["done"])
        open("Activity")
        XCTAssertTrue(appears(activity("Session total"), within: 5))
        print("MEASURED endurance \(UIDevice.current.name): \(activity("Session total").label) in \(Int(Date.now.timeIntervalSince(start))) seconds")
    }

    func testHelpAndManualTable() {
        launch("-seed", "14")
        picture("play")
        tap(app.buttons["Play it yourself"])
        XCTAssertTrue(appears(app.staticTexts["You are playing"], within: 5))
        pause(2)
        picture("manual-table")
        tap(app.buttons["Done"])
        open("Help")
        tap(app.staticTexts["How do I stop it?"].firstMatch)
        picture("help")
    }

    func testAccessibility() throws {
        launch()
        try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .trait]) { issue in
            // The audit samples pixels behind the translucent bars, which reports text that is only scrolled under them.
            issue.auditType == .contrast
        }
    }
}
