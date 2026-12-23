import AppKit
import SwiftUI

/// A window that never activates the app. It takes the keyboard only when a text field inside it is clicked.
final class IslandPanel: NSPanel {
    var onCancel: () -> Void = {}

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovable = false
        animationBehavior = .none
        setAccessibilityLabel("DynamicMac island")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) { onCancel() }

    /// AppKit would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Where the fingers move on the trackpad.
enum SwipeDirection { case up, down, left, right }

/// Hosts the SwiftUI content, and reports the pointer and file drags even while another app is active.
final class IslandHostView: NSView {
    var onPointerMoved: () -> Void = {}
    var onSwipe: (SwipeDirection) -> Void = { _ in }
    var onDragEntered: () -> Void = {}
    var onDragExited: () -> Void = {}
    var onDrop: (NSPasteboard) -> Bool = { _ in false }
    /// The visible island in screen coordinates. The rest of the window is empty.
    var islandFrame = CGRect.zero { didSet { if islandFrame != oldValue { track() } } }
    private var trackingArea: NSTrackingArea?
    private var swiped = CGSize.zero
    private var hasSwiped = false

    init() {
        super.init(frame: .zero)
        registerForDraggedTypes(Self.dropTypes)
    }

    func show(_ content: some View) {
        let host = FirstClickHostingView(rootView: content)
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.autoresizingMask = [.width, .height]
        host.frame = bounds
        addSubview(host)
    }

    private func track() {
        if let trackingArea { removeTrackingArea(trackingArea) }
        guard let window else { return }
        let area = NSTrackingArea(
            rect: convert(window.convertFromScreen(islandFrame), from: nil),
            options: [.mouseEnteredAndExited, .activeAlways], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    static let dropTypes: [NSPasteboard.PasteboardType] =
        [.fileURL, .png, .tiff, .URL, .string]
        + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func mouseEntered(with event: NSEvent) { onPointerMoved() }
    override func mouseExited(with event: NSEvent) { onPointerMoved() }

    /// Lists inside the island handle their own scrolling, and only the rest arrives here. A mouse wheel has no
    /// phases and does nothing.
    override func scrollWheel(with event: NSEvent) {
        if event.phase.contains(.began) { (swiped, hasSwiped) = (.zero, false) }
        guard event.phase.contains(.changed), !hasSwiped else { return }
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        swiped.width += event.scrollingDeltaX * sign
        swiped.height += event.scrollingDeltaY * sign
        guard max(abs(swiped.width), abs(swiped.height)) > 24 else { return }
        hasSwiped = true
        if abs(swiped.width) > abs(swiped.height) {
            onSwipe(swiped.width < 0 ? .left : .right)
        } else {
            onSwipe(swiped.height < 0 ? .up : .down)
        }
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let point = window?.convertPoint(toScreen: sender.draggingLocation) ?? .zero
        guard sender.draggingSource == nil, islandFrame.contains(point) else { return [] }
        onDragEntered()
        return .copy
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) { onDragExited() }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool { onDrop(sender.draggingPasteboard) }
}

/// Without this, the first click on an inactive window would only select the window.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
