import XCTest

/// The demo's sidebar as people reach it: the open panel passes Xcode's accessibility audit (every element described
/// and big enough to hit, text that scales, is not cut and stands out from what is behind it, traits that say what
/// each element is) in light and dark, at the largest text size and right to left; the swipe from the leading edge
/// opens it in both writing directions, and a tap beside it shuts it. Escape on a keyboard is proved in the kit's own
/// tests (`MidgarSidebarHostTests`), because a simulator without a hardware keyboard drops the key a UI test types.
@MainActor
final class SidebarAccessibilityTests: XCTestCase {
    private static let rightToLeft = ["-AppleTextDirection", "YES", "-NSForceRightToLeftWritingDirection", "YES"]
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTheOpenSidebarPassesTheAuditInLight() throws {
        try audit(launch(appearance: .light))
    }

    func testTheOpenSidebarPassesTheAuditInDark() throws {
        try audit(launch(appearance: .dark))
    }

    func testTheOpenSidebarPassesTheAuditAtTheLargestTextSize() throws {
        try audit(launch(arguments: Self.largestText))
    }

    func testTheOpenSidebarPassesTheAuditRightToLeft() throws {
        try audit(launch(arguments: Self.rightToLeft))
    }

    func testTheLeadingEdgeSwipeOpensItAndATapBesideItShutsIt() {
        swipeOpenAndTapBeside(launch(), rightToLeft: false)
    }

    func testTheLeadingEdgeSwipeOpensItRightToLeft() {
        swipeOpenAndTapBeside(launch(arguments: Self.rightToLeft), rightToLeft: true)
    }

    private func launch(appearance: XCUIDevice.Appearance = .light, arguments: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.appearance = appearance
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launchEnvironment["MIDGAR_DEMO_STAGED"] = "1"
        app.launch()
        return app
    }

    /// Opens the panel with its bar button and audits everything in it.
    private func audit(_ app: XCUIApplication) throws {
        let button = app.buttons["sidebar.button"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(app.buttons["sidebar.profile"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        var found: [String] = []
        try app.performAccessibilityAudit { issue in
            let identifier = issue.element?.identifier ?? ""
            guard issue.element == nil || identifier.hasPrefix("sidebar.") else { return true }
            found.append("\(issue.compactDescription) on \(identifier.isEmpty ? "an unnamed element" : identifier) (\(issue.element?.label ?? ""))")
            return true
        }
        XCTAssertEqual(found, [], found.joined(separator: "\n"))
    }

    /// Drags from the leading edge, the right one right to left, sees the panel come in on that side, and shuts it with
    /// a tap on the shade beside it.
    private func swipeOpenAndTapBeside(_ app: XCUIApplication, rightToLeft: Bool) {
        XCTAssertTrue(app.buttons["sidebar.button"].waitForExistence(timeout: 20))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: rightToLeft ? 0.995 : 0.005, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: rightToLeft ? 0.2 : 0.8, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        let profile = app.buttons["sidebar.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        let middle = app.frame.midX
        if rightToLeft {
            XCTAssertGreaterThan(profile.frame.midX, middle, "the panel comes in from the right")
        } else {
            XCTAssertLessThan(profile.frame.midX, middle, "the panel comes in from the left")
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: rightToLeft ? 0.03 : 0.97, dy: 0.5)).tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: profile)
        waitForExpectations(timeout: 5)
    }
}
