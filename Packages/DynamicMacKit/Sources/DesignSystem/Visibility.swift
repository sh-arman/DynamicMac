import AppKit
import SwiftUI

extension EnvironmentValues {
    /// `false` while the window is in the Dock or fully behind others.
    @Entry public var isOnScreen = true
}

extension View {
    /// Tells everything inside whether the window can be seen.
    public func tracksVisibility() -> some View { modifier(VisibilityTracker()) }

    /// Like `task`, but it also stops while the window cannot be seen, and starts again with it.
    public func whileVisible<ID: Equatable & Sendable>(
        id: ID = 0, _ work: @escaping @MainActor () async -> Void
    ) -> some View { modifier(VisibleWork(id: id, work: work)) }
}

private struct VisibleWork<ID: Equatable & Sendable>: ViewModifier {
    @Environment(\.isOnScreen) private var isOnScreen
    let id: ID
    let work: @MainActor () async -> Void

    private nonisolated struct Key: Equatable {
        let id: ID
        let isOnScreen: Bool
    }

    func body(content: Content) -> some View {
        content.task(id: Key(id: id, isOnScreen: isOnScreen)) { if isOnScreen { await work() } }
    }
}

private struct VisibilityTracker: ViewModifier {
    @State private var isOnScreen = true

    func body(content: Content) -> some View {
        content.environment(\.isOnScreen, isOnScreen).background(Reader(isOnScreen: $isOnScreen))
    }

    private struct Reader: NSViewRepresentable {
        @Binding var isOnScreen: Bool

        func makeNSView(context: Context) -> ReaderView { ReaderView() }

        func updateNSView(_ view: ReaderView, context: Context) {
            view.report = { if isOnScreen != $0 { isOnScreen = $0 } }
        }
    }

    private final class ReaderView: NSView {
        var report: ((Bool) -> Void)?

        override func viewWillMove(toWindow new: NSWindow?) {
            super.viewWillMove(toWindow: new)
            NotificationCenter.default.removeObserver(self)
            guard let new else { return }
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowChanged), name: NSWindow.didChangeOcclusionStateNotification,
                object: new)
        }

        @objc private func windowChanged() {
            if let window { report?(window.occlusionState.contains(.visible)) }
        }
    }
}
