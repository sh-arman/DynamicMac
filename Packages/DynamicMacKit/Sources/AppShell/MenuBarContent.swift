import AppKit
import ClipboardKit
import SwiftUI

public struct MenuBarScene: Scene {
    private let container: AppContainer

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some Scene {
        @Bindable var general = container.general
        MenuBarExtra(
            "DynamicMac", systemImage: "capsule.tophalf.filled", isInserted: $general.showsMenuBarIcon
        ) { MenuBarContent(container: container) }
        // The menus at the top of the screen while the app is in the Dock and in front.
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About DynamicMac") { container.openSettings(.about) }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { container.openSettings() }.keyboardShortcut(",")
            }
            CommandGroup(replacing: .newItem) {
                Button("Open DynamicMac") { container.openMain() }
                Button("Command Search") { container.run(.palette) }
                if container.storage != nil { Button("Clipboard History") { container.run(.history) } }
                if container.storage != nil { Button("New Note") { container.writeNote() } }
                Button("Open Island") { container.run(.island) }
                Button("System Monitor") { container.openMain(.system) }
                Button("Copy Text from Screen") { container.run(.screenText) }
            }
            CommandGroup(replacing: .help) {}
        }
    }
}

private struct MenuBarContent: View {
    let container: AppContainer

    var body: some View {
        if let problem = container.problem {
            Text(problem.message)
            Divider()
        }
        if let storage = container.storage {
            Button("New Note") { container.writeNote() }
            Button("Clipboard History") { container.run(.history) }
            ClipboardMenu(clipboard: storage.clipboard)
            Divider()
        }
        Button("Open DynamicMac") { container.openMain() }
        Button("Command Search") { container.run(.palette) }
        Button("Open Island") { container.run(.island) }
        Button("Copy Text from Screen") { container.run(.screenText) }
        Button("System Monitor") { container.openMain(.system) }
        Divider()
        Button("Settings…") { container.openSettings() }
            .keyboardShortcut(",")
        Button("Quit DynamicMac") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

private struct ClipboardMenu: View {
    let clipboard: ClipboardService

    var body: some View {
        switch clipboard.status {
        case .off:
            Button("Turn On Clipboard History") {
                clipboard.settings.isEnabled = true
                clipboard.refresh()
            }
        case .paused:
            Button("Resume Clipboard History") { clipboard.resume() }
        case .watching:
            PauseMenu("Pause Clipboard History", clipboard: clipboard)
        case .blocked:
            Text("macOS blocks clipboard reading")
        }
        Button("Save Current Copy Now") { clipboard.saveNow() }
    }
}
