import AppKit
import PlatformKit
import Quartz

/// Shows a file in Quick Look, in a window of its own so it outlives the island.
final class PreviewPanel {
    private var window: NSPanel?
    private var preview: QLPreviewView?
    private var file: ScopedFile?

    func show(_ item: TrayItem) {
        guard let file = item.file else { return }
        self.file = file
        if window == nil { makeWindow() }
        window?.title = file.url.lastPathComponent
        preview?.previewItem = file.url as NSURL
        window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() {
        guard let preview = QLPreviewView(frame: .zero, style: .normal) else { return }
        preview.shouldCloseWithWindow = false
        let window = EscapablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 520),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel, .utilityWindow], backing: .buffered,
            defer: true)
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.hidesOnDeactivate = false
        window.contentView = preview
        window.center()
        self.window = window
        self.preview = preview
    }
}

private final class EscapablePanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { close() }

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " " { close() } else { super.keyDown(with: event) }
    }
}
