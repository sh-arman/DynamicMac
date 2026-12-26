import AppKit
import AppShell
import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        // Up to version 0.3 Chrome could start the app as a helper of its extension, which no longer exists.
        if CommandLine.arguments.dropFirst().first?.hasPrefix("chrome-extension://") == true { return }
        DynamicMacApp.main()
    }
}

struct DynamicMacApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarScene(container: delegate.container)
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    let container: AppContainer = {
        quitIfAlreadyRunning()
        return .live()
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        container.start()
    }

    func applicationWillTerminate(_ notification: Notification) { container.finish() }

    /// Opening the app again leads to its main window, also when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        container.openMainWindow()
        return false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? { container.makeDockMenu() }

    /// Two copies would write to the same history. The sandbox does not let this one close the other.
    private static func quitIfAlreadyRunning() {
        guard !ProcessInfo.processInfo.arguments.contains(AppContainer.temporaryDataArgument),
            let id = Bundle.main.bundleIdentifier
        else { return }
        var isRunning: Bool {
            NSRunningApplication.runningApplications(withBundleIdentifier: id).contains { $0 != .current }
        }
        // After a complete reset the old one is still on its way out.
        for _ in 0..<30 where isRunning { RunLoop.current.run(until: .now + 0.1) }
        guard isRunning else { return }
        let alert = NSAlert()
        alert.messageText = "DynamicMac is already running"
        alert.informativeText = "To use this copy, first quit the other one from its icon in the menu bar."
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
        exit(0)
    }
}
