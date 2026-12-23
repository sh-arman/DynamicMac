import AppKit

/// A window over the current app that takes the keyboard but not that app's place, like Spotlight.
public final class KeyPanel: NSPanel {
    /// Returns `true` when it used the key, which then goes no further.
    public var onKeyDown: (NSEvent) -> Bool = { _ in false }

    public init(_ title: String) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        self.title = title
    }

    /// Puts content of this size a little above the middle of the display with the pointer.
    public func place(_ size: CGSize, margin: CGFloat) -> Bool {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return false }
        let size = CGSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
        setFrame(
            CGRect(
                x: area.midX - size.width / 2, y: area.midY - size.height / 2 + area.height * 0.04, width: size.width,
                height: size.height), display: true)
        return true
    }

    private func use(_ event: NSEvent) -> Bool {
        // While an input method is composing, every key belongs to it.
        (firstResponder as? NSTextView)?.hasMarkedText() != true && onKeyDown(event)
    }

    override public var canBecomeKey: Bool { true }

    override public func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, use(event) { return }
        super.sendEvent(event)
    }

    override public func performKeyEquivalent(with event: NSEvent) -> Bool {
        event.type == .keyDown && use(event) || super.performKeyEquivalent(with: event)
    }

    /// Clicking another window closes this one.
    override public func resignKey() {
        super.resignKey()
        // A popover of this window may be the one that took the keyboard.
        DispatchQueue.main.async { [weak self] in
            guard let self, !isKeyWindow, childWindows?.contains(where: \.isKeyWindow) != true else { return }
            orderOut(nil)
        }
    }
}
