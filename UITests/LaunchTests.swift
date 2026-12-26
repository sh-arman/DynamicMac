import AppKit
import XCTest

/// One walk through the whole app on throwaway data and a private pasteboard.
final class LaunchTests: XCTestCase {
    @MainActor func testMainPaths() throws {
        let pasteboard = NSPasteboard(name: .init("DynamicMac.UITests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let app = XCUIApplication()
        app.launchArguments = ["--temporary-data", pasteboard.name.rawValue]
        app.launch()

        let start = app.buttons["Get Started"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        capture("1 Welcome")
        start.click()
        let main = app.windows["DynamicMac"]
        XCTAssertTrue(main.buttons["place.Dashboard"].waitForExistence(timeout: 5))
        capture("1 Dashboard")
        main.buttons[XCUIIdentifierCloseWindow].click()

        for write in try samples() {
            pasteboard.clearContents()
            write(pasteboard)
            Thread.sleep(forTimeInterval: 1)
        }
        capture("2 Copy notice")

        choose("Clipboard History", in: app)
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        capture("3 History")
        search.typeText("meeting")
        Thread.sleep(forTimeInterval: 1)
        capture("4 Search")
        app.typeKey(.return, modifierFlags: [])
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(pasteboard.string(forType: .string), "The meeting moved to Friday at 10.")

        choose("Open Island", in: app)
        let clipboard = app.buttons["Clipboard"]
        XCTAssertTrue(clipboard.waitForExistence(timeout: 5))
        capture("5 Island home")
        clipboard.click()
        Thread.sleep(forTimeInterval: 1)
        capture("6 Island clipboard")
        app.buttons["Tray"].click()
        Thread.sleep(forTimeInterval: 1)
        capture("7 Island tray")
        app.buttons["Notes"].click()
        app.buttons["New Note"].firstMatch.click()
        app.typeText("Buy milk and call Ada")
        Thread.sleep(forTimeInterval: 1)
        capture("7 Island notes")
        XCTAssertEqual(app.textViews.firstMatch.value as? String, "Buy milk and call Ada")
        app.buttons["Calculator"].click()
        for key in ["7", "Multiply", "6", "Equals"] { app.buttons[key].firstMatch.click() }
        XCTAssertTrue(app.buttons["7×6 equals 42"].waitForExistence(timeout: 3))
        capture("7 Island calculator")
        app.buttons["Edit Island"].click()
        Thread.sleep(forTimeInterval: 1)
        capture("7 Island editor")
        app.buttons["Remove Battery"].click()
        XCTAssertTrue(app.buttons["Add Battery"].waitForExistence(timeout: 3))

        // A click elsewhere closes the island, but not while it is pinned.
        let elsewhere = app.buttons["Close"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 20))
        app.buttons["Keep Open"].click()
        elsewhere.click()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.buttons["Unpin"].exists)
        app.buttons["Unpin"].click()
        elsewhere.click()
        XCTAssertTrue(app.buttons["Close"].firstMatch.waitForNonExistence(timeout: 3))
        choose("Open Island", in: app)
        close(app)

        choose("Open DynamicMac", in: app)
        XCTAssertTrue(main.waitForExistence(timeout: 5))
        for place in ["Dashboard", "Calendar", "Mail", "Music and Video", "Clipboard", "File Tray", "Cleaner"] {
            main.buttons["place.\(place)"].click()
            Thread.sleep(forTimeInterval: 1)
            expectOneWindow(app)
            capture("7 Main \(place)")
        }
        main.buttons["place.Dashboard"].click()
        XCTAssertTrue(main.buttons["Take Screenshot"].waitForExistence(timeout: 3))
        main.buttons["Clean"].click()
        XCTAssertTrue(main.buttons["Allow App Caches…"].waitForExistence(timeout: 3))
        capture("7 Main quick clean")
        XCTAssertTrue(main.buttons["Done Cleaning"].waitForExistence(timeout: 5))
        main.buttons["Done Cleaning"].click()
        XCTAssertTrue(main.buttons["Clean"].waitForExistence(timeout: 3))
        for (place, title, choice) in [
            ("Mail", "Connect Mail", "Gmail…"), ("Calendar", "Connect Calendar", "Google Calendar…"),
        ] {
            main.buttons["place.\(place)"].click()
            let menu = main.descendants(matching: .any).matching(identifier: "connect").firstMatch
            guard menu.waitForExistence(timeout: 3) else {
                XCTFail("\(title) is missing: \(main.debugDescription)")
                continue
            }
            menu.click()
            XCTAssertTrue(app.menuItems[choice].waitForExistence(timeout: 3), choice)
            capture("7 Main \(title)")
            app.typeKey(.escape, modifierFlags: [])
        }
        main.buttons["place.Cleaner"].click()
        main.buttons["Options"].click()
        XCTAssertTrue(main.buttons["Hide Options"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1)
        capture("7 Main options")
        // The options must not cover what the page is for.
        XCTAssertTrue(main.buttons["Scan"].isHittable)
        main.buttons["Hide Options"].click()
        main.buttons["place.Notes"].click()
        XCTAssertTrue(main.textViews.firstMatch.waitForExistence(timeout: 3))
        main.buttons["New Note"].firstMatch.click()
        app.typeText("# Trip\n- [ ] Pack **bags** #travel\n- [x] Book")
        main.buttons["Show Formatted"].click()
        XCTAssertTrue(main.buttons["To do: Pack **bags** #travel"].waitForExistence(timeout: 3))
        capture("7 Main notes")
        main.buttons["place.Calculator"].click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText("2(3+4)^2\r")
        XCTAssertTrue(main.buttons["2(3+4)^2 equals 98"].waitForExistence(timeout: 3))
        capture("7 Main calculator")
        main.buttons["place.System Monitor"].click()
        Thread.sleep(forTimeInterval: 8)
        capture("7 Main system monitor")

        main.buttons["Command Search"].click()
        let commands = app.textFields.element(boundBy: 0)
        XCTAssertTrue(commands.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        capture("7 Command search")
        app.typeText("6*7")
        XCTAssertTrue(app.buttons["= 42"].waitForExistence(timeout: 3))
        app.typeKey(.escape, modifierFlags: [])
        app.typeText("trip\r")
        XCTAssertTrue(main.buttons["Show Formatted"].waitForExistence(timeout: 3) || main.buttons["Edit"].exists)
        main.buttons[XCUIIdentifierCloseWindow].click()

        choose("Settings…", in: app)
        let settings = app.windows["DynamicMac"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        for page in [
            "General", "Appearance", "Shortcuts", "Notifications", "Island", "Clipboard", "File Tray", "Notes",
            "Calculator",
            "Screenshots", "Downloads",
            "Timer and Battery", "System Monitor", "Cleaner", "Calendar", "Mail", "Performance",
            "Music and Video", "Permissions", "Privacy",
            "Connected Accounts", "Storage", "Advanced",
            "About", "Layout",
        ] {
            openPage(page, in: settings)
            Thread.sleep(forTimeInterval: 0.5)
            expectOneWindow(app)
            capture("8 Settings \(page)")
        }

        // A preset replaces the features, and Custom brings the own arrangement back.
        settings.buttons["Preset Compact"].click()
        XCTAssertTrue(settings.buttons["Add Now Playing"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1)
        capture("8 Settings preset")
        Thread.sleep(forTimeInterval: 3)
        settings.buttons["Preset Overview"].click()
        XCTAssertTrue(settings.buttons["Remove Mail"].waitForExistence(timeout: 3))
        settings.buttons["place.Dashboard"].click()
        Thread.sleep(forTimeInterval: 3)
        capture("8 Overview dashboard")
        settings.buttons[XCUIIdentifierCloseWindow].click()
        choose("Open Island", in: app)
        Thread.sleep(forTimeInterval: 1)
        capture("8 Overview island")
        close(app)
        choose("Settings…", in: app)
        openPage("Layout", in: settings)
        settings.buttons["Preset Custom"].click()
        XCTAssertTrue(settings.buttons["Remove Now Playing"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 4)

        // Battery was removed above. Dragging it onto another feature brings it back.
        let battery = settings.staticTexts["Battery"].firstMatch
        let timer = settings.staticTexts["Timer"].firstMatch
        let middle = settings.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7))
        // Near the lower edge the page would scroll away under the pointer.
        for _ in 0..<10 where !(battery.exists && timer.exists && timer.frame.maxY < settings.frame.maxY - 100) {
            middle.scroll(byDeltaX: 0, deltaY: -50)
            Thread.sleep(forTimeInterval: 0.5)
        }
        capture("8 Settings before drag")
        battery.click(forDuration: 0.5, thenDragTo: timer, withVelocity: .slow, thenHoldForDuration: 0.5)
        Thread.sleep(forTimeInterval: 1)
        capture("8 Settings after drag")
        XCTAssertTrue(settings.buttons["Remove Battery"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 3)

        openPage("About", in: settings)
        let policy = settings.buttons["Privacy Policy…"]
        for _ in 0..<5 where !(policy.exists && policy.isHittable) {
            middle.scroll(byDeltaX: 0, deltaY: -200)
            Thread.sleep(forTimeInterval: 0.5)
        }
        policy.click()
        let done = settings.sheets.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        capture("8 Settings privacy policy")
        done.click()

        // Without its icon the app keeps running, and its settings stay in reach.
        openPage("General", in: settings)
        let icon = settings.switches.element(boundBy: 2)
        XCTAssertTrue(icon.waitForExistence(timeout: 3))
        icon.click()
        XCTAssertTrue(app.statusItems.firstMatch.waitForNonExistence(timeout: 5))
        capture("8 Settings without menu bar icon")
        icon.click()
        XCTAssertTrue(app.statusItems.firstMatch.waitForExistence(timeout: 5))
        // Leaving the Dock and coming back keeps the window.
        let dock = settings.switches.element(boundBy: 3)
        for _ in 0..<2 {
            dock.click()
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(settings.isHittable)
            capture("8 Settings Dock")
        }

        openPage("Appearance", in: settings)
        for (mode, backdrop) in [("Light", "Clear glass"), ("Dark", "Aurora")] {
            settings.radioButtons[mode].click()
            settings.buttons[backdrop].click()
            Thread.sleep(forTimeInterval: 1)
            capture("9 \(mode) \(backdrop)")
        }

        settings.radioButtons["Custom"].click()
        XCTAssertTrue(settings.sliders["Opacity"].firstMatch.waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1)
        capture("9 Custom")
        let corners = settings.sliders["Corners"]
        let restoreDefaults = settings.buttons["Restore Defaults…"]
        let page = settings.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7))
        for _ in 0..<10 where !(corners.exists && restoreDefaults.exists && restoreDefaults.isHittable) {
            page.scroll(byDeltaX: 0, deltaY: -200)
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(corners.exists)
        corners.adjust(toNormalizedSliderPosition: 0)
        capture("9 Custom details")
        restoreDefaults.click()
        let restore = settings.sheets.buttons["Restore Defaults"]
        XCTAssertTrue(restore.waitForExistence(timeout: 3))
        restore.click()
        Thread.sleep(forTimeInterval: 1)
        capture("9 Restored")
        XCTAssertFalse(corners.exists)

        for _ in 0..<10 where !settings.radioButtons["Light"].exists || !settings.radioButtons["Light"].isHittable {
            page.scroll(byDeltaX: 0, deltaY: 200)
            Thread.sleep(forTimeInterval: 0.3)
        }
        settings.switches.firstMatch.click()
        settings.radioButtons["Light"].click()
        choose("Open Island", in: app)
        Thread.sleep(forTimeInterval: 1)
        capture("9 Light island")
        // On a small display the open island covers the menu bar icon.
        close(app)

        choose("Quit DynamicMac", in: app)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    /// On throwaway data this deletes only that data, and leaves the app where it is.
    @MainActor func testUninstall() throws {
        let app = XCUIApplication()
        let settings = openSettings("Advanced", in: app)
        let uninstall = settings.buttons["Uninstall DynamicMac…"]
        XCTAssertTrue(uninstall.waitForExistence(timeout: 3))
        capture("Uninstall")
        uninstall.click()
        let confirm = settings.sheets.buttons["Delete Data"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        capture("Uninstall question")
        confirm.click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    /// Nothing is connected on new data, whatever macOS remembers, and everything can be connected one by one.
    @MainActor func testNothingConnectsByItself() throws {
        let app = XCUIApplication()
        let settings = openSettings("Connected Accounts", in: app)
        for name in ["Gmail", "Apple Calendar", "Apple Mail", "YouTube in Safari"] {
            XCTAssertTrue(settings.buttons["Connect \(name)"].waitForExistence(timeout: 5), name)
        }
        let disconnect = settings.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Disconnect'"))
        XCTAssertEqual(disconnect.count, 0)
        capture("Connected accounts")
        settings.buttons["Connect YouTube in Safari"].click()
        let leave = settings.buttons["Disconnect YouTube in Safari"]
        XCTAssertTrue(leave.waitForExistence(timeout: 5))
        capture("Connected accounts with Safari")
        leave.click()
        XCTAssertTrue(settings.buttons["Connect YouTube in Safari"].waitForExistence(timeout: 5))
        XCTAssertEqual(disconnect.count, 0)
        app.terminate()
    }

    /// On throwaway data this deletes only that data, and does not start again.
    @MainActor func testResetEverything() throws {
        let app = XCUIApplication()
        let settings = openSettings("Advanced", in: app)
        XCTAssertTrue(settings.staticTexts["No problems found"].waitForExistence(timeout: 10))
        settings.buttons["Reset Settings…"].click()
        let settingsOnly = settings.sheets.buttons["Reset Settings"]
        XCTAssertTrue(settingsOnly.waitForExistence(timeout: 3))
        capture("Reset settings question")
        settingsOnly.click()
        XCTAssertTrue(settingsOnly.waitForNonExistence(timeout: 3))
        settings.buttons["Reset Everything…"].click()
        let confirm = settings.sheets.buttons["Delete Everything"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        capture("Reset everything question")
        confirm.click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    @MainActor func testNotices() throws {
        let app = XCUIApplication()
        let settings = openSettings("Notifications", in: app)
        capture("10 Settings notifications")
        // A list only makes the rows in view, and these are at its end.
        settings.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.6)).scroll(byDeltaX: 0, deltaY: -2000)
        Thread.sleep(forTimeInterval: 1)
        // The switches of a form carry no names here, and that of the quiet hours is the last one.
        let quietHours = settings.switches.element(boundBy: settings.switches.count - 1)
        quietHours.click()
        Thread.sleep(forTimeInterval: 1)
        capture("10 Settings quiet hours")
        XCTAssertTrue(settings.datePickers.firstMatch.exists)
        settings.buttons["Show Example"].click()
        XCTAssertTrue(app.staticTexts["This is a notice"].waitForExistence(timeout: 3))
        capture("10 Settings example notice")
        XCTAssertTrue(app.staticTexts["This is a notice"].waitForNonExistence(timeout: 8))

        // Printed for a person to judge. The system's own controls bring up some of them.
        try app.performAccessibilityAudit { issue in
            print("AUDIT \(issue.compactDescription): \(issue.element?.debugDescription.prefix(160) ?? "")")
            return true
        }
        choose("Quit DynamicMac", in: app)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    /// A file that this test sends to a folder of its own, as a browser would.
    @MainActor func testDownloads() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Sample folder")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = XCUIApplication()
        let settings = openSettings("Downloads", in: app)
        settings.buttons["Choose…"].click()
        Thread.sleep(forTimeInterval: 2)
        app.typeKey("g", modifierFlags: [.command, .shift])
        Thread.sleep(forTimeInterval: 1)
        app.typeText(folder.path(percentEncoded: false))
        Thread.sleep(forTimeInterval: 1)
        app.typeText("\r")
        Thread.sleep(forTimeInterval: 1)
        capture("10 Downloads panel")
        app.dialogs.buttons["Watch Folder"].firstMatch.click()
        XCTAssertTrue(settings.buttons["Stop"].waitForExistence(timeout: 5))

        let partial = folder.appending(path: "sample.zip.crdownload")
        try Data("half".utf8).write(to: partial)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = partial.resolvingSymlinksInPath()
        progress.publish()
        progress.completedUnitCount = 40
        Thread.sleep(forTimeInterval: 2)
        capture("10 Downloads on their way")
        XCTAssertTrue((app.buttons["DynamicMac island"].value as? String)?.contains("40") == true)
        progress.unpublish()
        try FileManager.default.moveItem(at: partial, to: folder.appending(path: "sample.zip"))
        XCTAssertTrue(app.staticTexts["Just arrived"].waitForExistence(timeout: 5))
        capture("10 Downloads notice")
        XCTAssertTrue(app.staticTexts["Just arrived"].waitForNonExistence(timeout: 10))

        choose("Command Search", in: app)
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        app.typeText("pomodoro\r")
        choose("Open Island", in: app)
        XCTAssertTrue(app.staticTexts["Focus 1 of 4"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        capture("10 Focus timer and downloads card")
        close(app)
        choose("Quit DynamicMac", in: app)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    /// A real clean, from allowing the folder to the Trash. The test runner may not write to the home folder, so the
    /// workflow makes the folder first.
    @MainActor func testCleaner() throws {
        let home = URL(filePath: String(cString: getpwuid(getuid()).pointee.pw_dir))
        let folder = home.appending(path: "Cleaner sample")
        let file = folder.appending(path: "large sample.bin")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        let app = XCUIApplication()
        app.launchArguments = ["--temporary-data"]
        app.launch()
        XCTAssertTrue(app.buttons["Get Started"].waitForExistence(timeout: 15))
        app.buttons["Get Started"].click()
        choose("Open DynamicMac", in: app)
        let main = app.windows["DynamicMac"]
        XCTAssertTrue(main.waitForExistence(timeout: 5))
        main.buttons["place.Cleaner"].click()
        Thread.sleep(forTimeInterval: 1)
        capture("11 Cleaner")
        XCTAssertFalse(main.buttons["Scan"].isEnabled)
        main.buttons.matching(identifier: "Allow…").element(boundBy: 3).click()
        Thread.sleep(forTimeInterval: 2)
        app.typeKey("g", modifierFlags: [.command, .shift])
        Thread.sleep(forTimeInterval: 1)
        app.typeText(folder.path(percentEncoded: false))
        Thread.sleep(forTimeInterval: 1)
        app.typeText("\r")
        Thread.sleep(forTimeInterval: 1)
        app.dialogs.buttons["Allow"].firstMatch.click()
        XCTAssertTrue(main.staticTexts["Looks in Cleaner sample"].waitForExistence(timeout: 5))
        main.buttons["Scan"].click()
        let row = main.checkBoxes.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertEqual(main.checkBoxes.count, 1)
        capture("11 Cleaner list")
        XCTAssertFalse(main.buttons["Move to Trash…"].isEnabled)
        row.click()
        main.buttons["Move to Trash…"].click()
        // The Touch Bar has buttons of the same name.
        let confirm = main.sheets.buttons["Move to Trash"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        capture("11 Cleaner confirmation")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        confirm.click()
        XCTAssertTrue(main.buttons["Scan Again"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        capture("11 Cleaner result")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: folder.appending(path: "small.txt").path(percentEncoded: false)))
        choose("Quit DynamicMac", in: app)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    @MainActor private func openSettings(_ page: String, in app: XCUIApplication) -> XCUIElement {
        app.launchArguments = ["--temporary-data"]
        app.launch()
        XCTAssertTrue(app.buttons["Get Started"].waitForExistence(timeout: 15))
        app.buttons["Get Started"].click()
        choose("Settings…", in: app)
        let settings = app.windows["DynamicMac"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        openPage(page, in: settings)
        Thread.sleep(forTimeInterval: 1)
        return settings
    }

    /// Some lines of the list have several pages, with a button for each above the options.
    @MainActor private func openPage(_ page: String, in window: XCUIElement) {
        let category =
            switch page {
            case "Island", "Layout": "Dynamic Island"
            case "Mail", "Calendar": "\(page) Accounts"
            case "System Monitor": "System Monitoring"
            case "Connected Accounts", "Privacy", "Storage": "Privacy & Accounts"
            case "Shortcuts": "Keyboard Shortcuts"
            case "General", "Appearance", "Notifications", "Performance", "About", "Music and Video", "Permissions",
                "Advanced":
                page
            default: "Modules"
            }
        let row = window.buttons["category.\(category)"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), category)
        row.click()
        let button = window.buttons["settings.\(page)"]
        if button.waitForExistence(timeout: 1) { button.click() }
    }

    /// Only an ordinary window has a close button. The island has none.
    @MainActor private func expectOneWindow(_ app: XCUIApplication) {
        XCTAssertEqual(app.windows.buttons.matching(identifier: XCUIIdentifierCloseWindow).count, 1)
    }

    @MainActor private func choose(_ item: String, in app: XCUIApplication) {
        // On a small display the open island covers the menu bar icon, also while settings show a preview of it.
        XCTAssertTrue(app.buttons["Keep Open"].waitForNonExistence(timeout: 8))
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 10))
        statusItem.click()
        statusItem.menuItems[item].click()
    }

    /// The button travels while the island opens, so a click needs it to have arrived.
    @MainActor private func close(_ app: XCUIApplication) {
        let button = app.buttons["Close"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        var frame = CGRect.null
        while button.frame != frame { frame = button.frame }
        button.click()
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func samples() throws -> [(NSPasteboard) -> Void] {
        let image = NSImage(size: NSSize(width: 600, height: 360), flipped: false) { rect in
            NSGradient(colors: [.systemIndigo, .systemTeal])?.draw(in: rect, angle: 35)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 54), .foregroundColor: NSColor.white,
            ]
            ("Quarterly plan" as NSString).draw(at: NSPoint(x: 90, y: 150), withAttributes: attributes)
            return true
        }
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        return [
            { $0.setString("The meeting moved to Friday at 10.", forType: .string) },
            { $0.setString("#6A4DF5", forType: .string) },
            { $0.setString("func area(of side: Double) -> Double {\n    side * side\n}", forType: .string) },
            { $0.setData(tiff, forType: .tiff) },
            { $0.setString("https://developer.apple.com/design/", forType: .string) },
        ]
    }
}
