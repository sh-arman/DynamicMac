import AppKit
import SwiftUI

extension View {
    /// Offers every key press in this window to `use` before anything else gets it. It returns `true` for a key that
    /// it used. A disabled view gets none.
    public func onKeys(_ use: @escaping (NSEvent) -> Bool) -> some View { background(KeyCatcher(use: use)) }
}

private struct KeyCatcher: NSViewRepresentable {
    @Environment(\.isEnabled) private var isEnabled
    let use: (NSEvent) -> Bool

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) { view.use = isEnabled ? use : nil }

    final class CatcherView: NSView {
        var use: ((NSEvent) -> Bool)?
        private var monitor: Any?

        /// A view that goes away leaves its window first, so nothing stays behind.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                // AppKit calls this on the main thread, but its declaration does not say so.
                nonisolated(unsafe) let pressed = event
                return MainActor.assumeIsolated { self?.offer(pressed) ?? false } ? nil : event
            }
        }

        private func offer(_ event: NSEvent) -> Bool {
            guard let window, event.window === window, let use else { return false }
            // While an input method is composing, every key belongs to it.
            return (window.firstResponder as? NSTextView)?.hasMarkedText() != true && use(event)
        }
    }
}
