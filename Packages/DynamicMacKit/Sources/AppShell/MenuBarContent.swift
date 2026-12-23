import AppKit
import ClipboardKit
import SwiftUI

public struct MenuBarContent: View {
    private let container: AppContainer

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        if let problem = container.problem {
            Text(problem.message)
            Divider()
        }
        if let storage = container.storage {
            Button("Clipboard History") { container.run(.history) }
            ClipboardMenu(clipboard: storage.clipboard)
            Divider()
        }
        Button("Open Island") { container.run(.island) }
        Button("Copy Text from Screen") { container.run(.screenText) }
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
            Menu("Pause Clipboard History") {
                Button("For 5 Minutes") { clipboard.pause(for: 300) }
                Button("For 1 Hour") { clipboard.pause(for: 3600) }
                Button("Until I Resume") { clipboard.pause(for: nil) }
            }
        case .blocked:
            Text("macOS blocks clipboard reading")
        }
        Button("Save Current Copy Now") { clipboard.saveNow() }
    }
}
