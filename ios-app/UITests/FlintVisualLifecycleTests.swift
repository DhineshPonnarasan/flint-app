import XCTest

/// Genuine Home-button background -> foreground lifecycle check for the
/// Golden Hour welcome screen. Animation must resume after returning to the
/// foreground without crashing, freezing on a stale frame, or losing the
/// welcome screen. Uses the same DEBUG fixture launch arguments as
/// FlintFixtureUITests onboarding: onboarded=NO plus the "transient"
/// authorization scenario, because RootView shows the welcome screen only
/// while authorization is not approved (`-FlintUIPreview` would mark it
/// approved immediately and skip straight to Today).
final class FlintVisualLifecycleTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testWelcomeResumesAfterBackgrounding() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-flint.onboarded", "NO",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            "-FlintUIPreviewAuthorizationScenario", "transient",
        ]
        defer { app.terminate() }
        app.launch()

        let begin = app.buttons["Begin"]
        XCTAssertTrue(begin.waitForExistence(timeout: 10), "welcome Begin button should render")
        XCTAssertTrue(begin.isHittable)
        let before = XCUIScreen.main.screenshot()

        // Genuine backgrounding via the Home button, held for several seconds.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 5)

        app.activate()
        XCTAssertTrue(begin.waitForExistence(timeout: 10), "welcome screen should return in the foreground")
        XCTAssertTrue(begin.isHittable)

        let after = XCUIScreen.main.screenshot()
        // Animation (birds/water/grass) must have advanced: the resumed frame
        // must not be the stale pre-background frame.
        XCTAssertNotEqual(before.pngRepresentation, after.pngRepresentation)

        let attachment = XCTAttachment(screenshot: after)
        attachment.name = "welcome-after-foreground"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
