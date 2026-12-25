import SwiftUI

/// Something that changes every second, in a place of its own. Without it, SwiftUI goes through everything else in the
/// window again for each change. Give it a fixed size, because its content has no say in the layout around it.
public struct Detached<Content: View>: NSViewRepresentable {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public func makeNSView(context: Context) -> NSHostingView<Content> {
        let host = FirstClickHost(rootView: content)
        host.sizingOptions = []
        host.safeAreaRegions = []
        return host
    }

    public func updateNSView(_ host: NSHostingView<Content>, context: Context) { host.rootView = content }

    /// The island is never the active window, and its first click has to count.
    private final class FirstClickHost: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}
