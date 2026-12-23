import XCTest

/// Probe 6. Removed once the answer is recorded.
final class PanelProbeTests: XCTestCase {
    @MainActor func testReachesANonActivatingPanel() throws {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["PROBE_APP"])
        let app = XCUIApplication(url: URL(filePath: path))
        app.launch()
        app.buttons["2. Show or hide the island panel"].click()
        let button = app.buttons["Panel button"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.click()
        let log = app.textViews.firstMatch.value as? String ?? ""
        add(XCTAttachment(string: log))
        XCTAssertTrue(log.contains("6: panel button clicked"), log)
        app.terminate()
    }
}
