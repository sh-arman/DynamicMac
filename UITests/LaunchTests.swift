import XCTest

final class LaunchTests: XCTestCase {
    @MainActor func testOpensSettingsFromTheMenuBarAndQuits() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--temporary-data"]
        app.launch()

        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 10))
        statusItem.click()
        statusItem.menuItems["Settings…"].click()
        let storage = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Storage is ready'"))
        XCTAssertTrue(storage.firstMatch.waitForExistence(timeout: 10))

        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)

        statusItem.click()
        statusItem.menuItems["Quit DynamicMac"].click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }
}
