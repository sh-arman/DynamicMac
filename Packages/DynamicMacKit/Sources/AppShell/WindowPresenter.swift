import AppKit
import DesignSystem
import SwiftUI

/// Owns the one ordinary window of the app. A menu bar app is never frontmost, so it has to step forward first.
final class WindowPresenter {
    private lazy var window = makeWindow()
    private let onClose: () -> Void

    init(onClose: @escaping () -> Void) { self.onClose = onClose }

    var isShowing: Bool { window.isKeyWindow }

    func show(@ViewBuilder content: () -> some View) {
        let window = prepare(content: content)
        // The plain `activate()` is only a request, and macOS can turn it down for a menu bar app at launch.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func prepare(@ViewBuilder content: () -> some View) -> NSWindow {
        if !(window.contentView is NSHostingView<AnyView>) {
            let host = NSHostingView(
                rootView: AnyView(content().frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea()))
            host.sizingOptions = []
            window.contentView = host
        }
        return window
    }

    /// macOS can hide or send back the window of an app that enters or leaves the Dock.
    func setPolicy(_ policy: NSApplication.ActivationPolicy) {
        let isOpen = window.isVisible
        NSApp.setActivationPolicy(policy)
        guard isOpen else { return }
        Task {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func makeWindow() -> NSWindow {
        let window = ContentWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1080, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered,
            defer: true)
        window.title = "DynamicMac"
        window.isReleasedWhenClosed = false
        window.contentMinSize = CGSize(width: 920, height: 600)
        // The content draws its own glass up to the edges.
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.center()
        window.onClose = onClose
        return window
    }
}

/// Keeps its place after closing but not its content, which would otherwise go on working unseen.
private final class ContentWindow: NSWindow {
    var onClose: () -> Void = {}

    override func close() {
        super.close()
        // The button that closed it may be inside the content, so that has to finish first.
        Task {
            guard !isVisible else { return }
            contentView = nil
            onClose()
        }
    }
}
