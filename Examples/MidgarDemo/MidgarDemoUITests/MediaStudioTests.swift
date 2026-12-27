import XCTest

/// The media module as a finger and as VoiceOver meet it, in the demo's own shell.
@MainActor
final class MediaStudioTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func open(_ scene: String, pace: String = "2") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["MIDGAR_DEMO_SHELL": "media", "MIDGAR_MEDIA_SCENE": scene, "MIDGAR_MEDIA_PACE": pace]
        app.launch()
        return app
    }

    /// What Apple's audit finds, less the demo's own buttons and what it can name no element for.
    private func audit(_ app: XCUIApplication) throws {
        var found: [String] = []
        try app.performAccessibilityAudit { issue in
            let label = issue.element?.label ?? ""
            guard issue.element != nil, !["Make", "More", "Paint", "Fail"].contains(label) else { return true }
            found.append("\(issue.compactDescription): \(label)")
            return true
        }
        XCTAssertEqual(found, [])
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testAPictureIsMadeAndStands() throws {
        let app = open("rest")
        app.buttons["Make"].tap()
        let made = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'A lighthouse' AND isEnabled == 1")).firstMatch
        XCTAssertTrue(made.waitForExistence(timeout: 12))
    }

    func testOptionsCanBeSetAndReset() throws {
        let app = open("options")
        let max = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Max'")).firstMatch
        XCTAssertTrue(max.waitForExistence(timeout: 5))
        max.tap()
        XCTAssertTrue(max.isSelected)
        let reset = app.buttons["Reset"]
        app.buttons["Tall, 9 : 16"].tap()
        XCTAssertTrue(app.buttons["Tall, 9 : 16"].isSelected)
        XCTAssertTrue(reset.isEnabled)
        reset.tap()
        XCTAssertFalse(app.buttons["Tall, 9 : 16"].isSelected)
        try audit(app)
    }

    func testASizeSaysWhatTheWholeOrderCosts() throws {
        let app = open("options")
        let large = app.buttons.matching(NSPredicate(format: "label CONTAINS '2K'")).firstMatch
        XCTAssertTrue(large.waitForExistence(timeout: 5))
        XCTAssertEqual(large.value as? String, "2 edits")
        large.tap()
        XCTAssertTrue(large.isSelected)
        let three = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '3' AND value == '6 edits'")).firstMatch
        XCTAssertTrue(three.waitForExistence(timeout: 2))
        keep("sizes")
        try audit(app)
    }

    func testARegionIsPaintedAndTakenBack() throws {
        let app = open("region")
        let middle = app.buttons["Middle"]
        XCTAssertTrue(middle.waitForExistence(timeout: 5))
        let done = app.navigationBars.buttons.element(boundBy: 1)
        XCTAssertFalse(done.isEnabled)
        let start = middle.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2))
        start.press(forDuration: 0.05, thenDragTo: middle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.9)))
        XCTAssertTrue(done.isEnabled)
        keep("painted")
        app.buttons["Undo"].tap()
        XCTAssertFalse(done.isEnabled)
        try audit(app)
    }

    func testTheShelfAndTheStageAreRead() throws {
        let app = open("done")
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.cells.count, 4)
        app.cells.element(boundBy: 2).tap()
        XCTAssertTrue(app.cells.element(boundBy: 2).isSelected)
        try audit(app)
    }

    func testAPhoneOnItsSideKeepsThePictureAndTheShelf() throws {
        let app = open("done")
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.windows.firstMatch.wait(for: \.frame.isWide, toEqual: true, timeout: 5))
        XCTAssertTrue(app.cells.firstMatch.isHittable)
        keep("on its side")
        try audit(app)
    }
}

private extension CGRect {
    var isWide: Bool { width > height }
}
