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
        appearance = NSAppearance(named: .darkAqua)
        setAccessibilityLabel("DynamicMac island")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) { onCancel() }

    /// AppKit would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Hosts the SwiftUI content, and reports the pointer and file drags even while another app is active.
final class IslandHostView: NSView {
    var onPointerEntered: () -> Void = {}
    var onDragEntered: () -> Void = {}
    var onDragExited: () -> Void = {}
    var onDrop: (NSPasteboard) -> Bool = { _ in false }

    init(content: some View) {
        super.init(frame: .zero)
        let host = FirstClickHostingView(rootView: content)
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.autoresizingMask = [.width, .height]
        host.frame = bounds
        addSubview(host)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        registerForDraggedTypes(Self.dropTypes)
    }

    static let dropTypes: [NSPasteboard.PasteboardType] =
        [.fileURL, .png, .tiff, .URL, .string]
        + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func mouseEntered(with event: NSEvent) { onPointerEntered() }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSource == nil else { return [] }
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
