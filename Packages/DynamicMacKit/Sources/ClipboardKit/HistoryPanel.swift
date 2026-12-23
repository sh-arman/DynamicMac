import AppKit
import Carbon.HIToolbox
import DesignSystem
import SwiftUI

/// Shows the searchable history over the current app, without taking that app's place.
public final class HistoryPanel {
    private static let size = CGSize(width: 860, height: 540)
    /// Room for the shadow.
    private static let margin: CGFloat = 40

    private let panel: KeyPanel
    private let model: HistoryModel

    public init(service: ClipboardService, appearance: AppearanceSettings) {
        let panel = KeyPanel()
        self.panel = panel
        let model = HistoryModel(service: service) { [weak panel] in panel?.orderOut(nil) }
        self.model = model
        let host = NSHostingView(
            rootView: HistoryView(model: model).frame(width: Self.size.width, height: Self.size.height)
                .padding(Self.margin)
                .styled(by: appearance))
        host.sizingOptions = []
        panel.contentView = host
        panel.onKeyDown = { [weak self] in self?.handle($0) ?? false }
    }

    public func toggle() {
        if panel.isVisible { hide() } else { show() }
    }

    public func show() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let size = CGSize(width: Self.size.width + 2 * Self.margin, height: Self.size.height + 2 * Self.margin)
        panel.setFrame(
            CGRect(
                x: area.midX - size.width / 2, y: area.midY - size.height / 2 + area.height * 0.04, width: size.width,
                height: size.height), display: true)
        model.reset()
        panel.makeKeyAndOrderFront(nil)
    }

    public func hide() { panel.orderOut(nil) }

    /// Returns `true` when the key was used here and must not reach the search field.
    private func handle(_ event: NSEvent) -> Bool {
        // While an input method is composing, every key belongs to it.
        if (panel.firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch (Int(event.keyCode), modifiers) {
        case (kVK_Escape, []): if model.query.text.isEmpty { hide() } else { model.query.text = "" }
        case (kVK_DownArrow, []): model.move(by: 1)
        case (kVK_UpArrow, []): model.move(by: -1)
        case (kVK_PageDown, []): model.move(by: 8)
        case (kVK_PageUp, []): model.move(by: -8)
        case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []): model.use()
        case (kVK_Return, .shift): model.use(plainText: true)
        case (kVK_Delete, .command): model.perform { await $0.delete($1) }
        case (_, .command):
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "c":
                // Selected text in the preview copies as usual.
                if let text = panel.firstResponder as? NSTextView, text.selectedRange().length > 0 { return false }
                model.use()
            case "p": model.perform { await $0.setPinned(!$1.isPinned, $1) }
            case "d": model.perform { await $0.setFavorite(!$1.isFavorite, $1) }
            case "o": model.perform { await $0.open($1) }
            case "w": hide()
            case let digit? where Int(digit).map((1...9).contains) == true: model.use(at: (Int(digit) ?? 1) - 1)
            default: return false
            }
        default: return false
        }
        return true
    }
}

private final class KeyPanel: NSPanel {
    var onKeyDown: (NSEvent) -> Bool = { _ in false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        title = "Clipboard History"
    }

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKeyDown(event) { return }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        event.type == .keyDown && onKeyDown(event) || super.performKeyEquivalent(with: event)
    }

    /// Clicking another window closes this one, like Spotlight.
    override func resignKey() {
        super.resignKey()
        // A popover of this window may be the one that took the keyboard.
        DispatchQueue.main.async { [weak self] in
            guard let self, !isKeyWindow, childWindows?.contains(where: \.isKeyWindow) != true else { return }
            orderOut(nil)
        }
    }
}
