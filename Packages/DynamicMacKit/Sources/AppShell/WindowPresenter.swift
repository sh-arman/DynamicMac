import AppKit
import DesignSystem
import SwiftUI

/// Opens the app's ordinary windows. A menu bar app is never frontmost, so it has to step forward first.
final class WindowPresenter {
    private var windows: [String: NSWindow] = [:]

    func show(_ title: String, size: CGSize, isResizable: Bool = false, @ViewBuilder content: () -> some View) {
        let window = window(title, size: size, isResizable: isResizable, content: content)
        // The plain `activate()` is only a request, and macOS can turn it down for a menu bar app at launch.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func window(
        _ title: String, size: CGSize, isResizable: Bool = false, @ViewBuilder content: () -> some View
    ) -> NSWindow {
        let window = windows[title] ?? makeWindow(title, size: size, isResizable: isResizable)
        windows[title] = window
        if !(window.contentView is NSHostingView<AnyView>) {
            let host = NSHostingView(
                rootView: AnyView(content().frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea()))
            host.sizingOptions = []
            window.contentView = host
        }
        return window
    }

    /// macOS can hide or send back the windows of an app that enters or leaves the Dock.
    func setPolicy(_ policy: NSApplication.ActivationPolicy) {
        let open = windows.values.filter(\.isVisible)
        NSApp.setActivationPolicy(policy)
        guard !open.isEmpty else { return }
        Task {
            NSApp.activate(ignoringOtherApps: true)
            for window in open { window.makeKeyAndOrderFront(nil) }
        }
    }

    func close(_ title: String) {
        windows[title]?.close()
        windows[title] = nil
    }

    private func makeWindow(_ title: String, size: CGSize, isResizable: Bool) -> NSWindow {
        let window = ContentWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: true)
        window.title = title
        window.isReleasedWhenClosed = false
        if isResizable {
            window.styleMask.insert(.resizable)
            window.contentMinSize = size
        }
        // The content draws its own glass up to the edges.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.center()
        return window
    }
}

/// Keeps its place after closing but not its content, which would otherwise go on working unseen.
private final class ContentWindow: NSWindow {
    override func close() {
        super.close()
        // The button that closed it may be inside the content, so that has to finish first.
        Task { if !isVisible { contentView = nil } }
    }
}
