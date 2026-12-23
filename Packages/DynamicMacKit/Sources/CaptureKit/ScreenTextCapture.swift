import AppKit
import CoreKit
import ScreenCaptureKit

/// Lets the user drag a box over anything on screen and copies the text inside it.
public final class ScreenTextCapture {
    public enum Outcome: Sendable, Equatable {
        case text(String)
        case nothingFound
        case needsPermission
        case failed
        case cancelled
    }

    private var windows: [SelectionWindow] = []
    private let language: String?
    private let onFinish: (Outcome) -> Void

    public init(language: String?, onFinish: @escaping (Outcome) -> Void) {
        self.language = language
        self.onFinish = onFinish
    }

    public func start() {
        guard windows.isEmpty else { return }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            onFinish(.needsPermission)
            return
        }
        windows = NSScreen.screens.map { screen in
            SelectionWindow(screen: screen) { [weak self] selection in self?.finish(selection, on: screen) }
        }
        for window in windows { window.orderFrontRegardless() }
        let mouse = NSEvent.mouseLocation
        (windows.first { $0.frame.contains(mouse) } ?? windows.first)?.makeKey()
    }

    private func finish(_ selection: CGRect?, on screen: NSScreen) {
        for window in windows { window.close() }
        windows = []
        guard let selection, selection.width > 4, selection.height > 4,
            let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
                .uint32Value
        else {
            onFinish(.cancelled)
            return
        }
        // ScreenCaptureKit counts from the top of the display.
        let area = CGRect(
            x: selection.minX, y: screen.frame.height - selection.maxY, width: selection.width, height: selection.height
        )
        let scale = screen.backingScaleFactor
        Task {
            // Gives the window server time to remove the selection windows.
            try? await Task.sleep(for: .milliseconds(60))
            onFinish(await Self.recognize(area, displayID: displayID, scale: scale, language: language))
        }
    }

    @concurrent private nonisolated static func recognize(
        _ area: CGRect, displayID: UInt32, scale: CGFloat, language: String?
    ) async -> Outcome {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else { return .failed }
            let configuration = SCStreamConfiguration()
            configuration.sourceRect = area
            configuration.width = Int(area.width * scale)
            configuration.height = Int(area.height * scale)
            configuration.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(display: display, excludingWindows: []), configuration: configuration)
            let text = try await TextRecognizer.text(in: image, language: language)
            return text.isEmpty ? .nothingFound : .text(text)
        } catch {
            Log.app.error("Screen text capture failed: \(error.localizedDescription, privacy: .private)")
            return .failed
        }
    }
}

private final class SelectionWindow: NSPanel {
    init(screen: NSScreen, onSelect: @escaping (CGRect?) -> Void) {
        super.init(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = SelectionView(onSelect: onSelect)
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { (contentView as? SelectionView)?.cancel() }
}

private final class SelectionView: NSView {
    private let onSelect: (CGRect?) -> Void
    private var start: NSPoint?
    private var selection = CGRect.zero

    init(onSelect: @escaping (CGRect?) -> Void) {
        self.onSelect = onSelect
        super.init(frame: .zero)
        setAccessibilityLabel("Drag to select the text to copy. Press Escape to cancel.")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func cancel() { onSelect(nil) }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func rightMouseDown(with event: NSEvent) { cancel() }
    override func mouseDown(with event: NSEvent) { start = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let end = event.locationInWindow
        selection = CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x), height: abs(start.y - end.y)
        ).intersection(bounds)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) { onSelect(selection) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.28).setFill()
        bounds.fill()
        guard !selection.isEmpty else { return }
        NSColor.clear.setFill()
        selection.fill(using: .copy)
        NSColor.controlAccentColor.setStroke()
        let border = NSBezierPath(rect: selection)
        border.lineWidth = 2
        border.stroke()
    }
}
