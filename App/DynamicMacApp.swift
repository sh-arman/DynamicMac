import AppKit
import AppShell
import SwiftUI

@main
struct DynamicMacApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("DynamicMac", systemImage: "capsule.tophalf.filled") {
            MenuBarContent(container: delegate.container)
        }
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    let container = AppContainer.live()

    func applicationDidFinishLaunching(_ notification: Notification) {
        container.start()
    }
}
