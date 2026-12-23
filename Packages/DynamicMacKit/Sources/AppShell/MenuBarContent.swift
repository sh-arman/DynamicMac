import AppKit
import SwiftUI

public struct MenuBarContent: View {
    private let container: AppContainer
    @Environment(\.openSettings) private var openSettings

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        if let problem = container.problem {
            Text(problem.message)
            Divider()
        }
        Button("Settings…") {
            // A menu bar app is never frontmost, so its window would open behind others.
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Divider()
        Button("Quit DynamicMac") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
