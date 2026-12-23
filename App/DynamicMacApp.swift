import AppShell
import SwiftUI

@main
struct DynamicMacApp: App {
    @State private var container = AppContainer.live()

    var body: some Scene {
        MenuBarExtra("DynamicMac", systemImage: "capsule.fill") {
            MenuBarContent(container: container)
        }
        Settings {
            SettingsView(container: container)
        }
    }
}
