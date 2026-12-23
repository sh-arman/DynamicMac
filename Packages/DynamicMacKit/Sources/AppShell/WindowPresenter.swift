import AppKit
import DesignSystem
import SwiftUI

/// Opens the app's ordinary windows. A menu bar app is never frontmost, so it has to step forward first.
final class WindowPresenter {
    private var windows: [String: NSWindow] = [:]

    func show(_ title: String, size: CGSize, @ViewBuilder content: () -> some View) {
        let window = windows[title] ?? makeWindow(title, size: size, content: content())
        windows[title] = window
        // The plain `activate()` is only a request, and macOS can turn it down for a menu bar app at launch.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func close(_ title: String) {
        windows[title]?.close()
        windows[title] = nil
    }

    private func makeWindow(_ title: String, size: CGSize, content: some View) -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: true)
        window.title = title
        window.isReleasedWhenClosed = false
        // The content draws its own glass up to the edges.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isMovableByWindowBackground = true
        window.contentViewController = NSHostingController(
            rootView: content.frame(width: size.width, height: size.height).ignoresSafeArea())
        window.setContentSize(size)
        window.center()
        return window
    }
}
