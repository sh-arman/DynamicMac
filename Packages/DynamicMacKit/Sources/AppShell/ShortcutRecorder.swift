import AppKit
import Carbon.HIToolbox
import PlatformKit
import SwiftUI

/// A button that records the next key combination.
struct ShortcutRecorder: View {
    let command: AppCommand
    let model: ShortcutModel
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            if model.conflicts.contains(command) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help("Another app or macOS already uses this shortcut")
                    .accessibilityLabel("Already in use")
            }
            Button(monitor != nil ? "Type a shortcut" : model.shortcuts[command]?.label ?? "None") {
                if monitor == nil { record() } else { stop() }
            }
            .frame(minWidth: 110, alignment: .trailing)
            Button("Remove Shortcut for \(command.title)", systemImage: "xmark.circle.fill") {
                model.set(nil, for: command)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("Remove this shortcut")
            .disabled(model.shortcuts[command] == nil)
        }
        .onDisappear(perform: stop)
        // A closed settings window keeps its views, so recording must also end with the window.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func record() {
        model.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let shortcut = Shortcut(event: event)
            let isEscape = Int(event.keyCode) == kVK_Escape
            MainActor.assumeIsolated {
                if let shortcut { model.set(shortcut, for: command) }
                if shortcut != nil || isEscape { stop() }
            }
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        model.resume()
    }
}
