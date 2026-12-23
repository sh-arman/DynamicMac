import AppKit
import SwiftUI

/// Handles the mouse for one tile. SwiftUI can only drag one item before macOS 26, and cannot forbid moving the original.
struct TrayDragSource: NSViewRepresentable {
    let item: TrayItem
    let service: TrayService
    let preview: (TrayItem) -> Void

    func makeNSView(context: Context) -> DragView { DragView() }

    func updateNSView(_ view: DragView, context: Context) {
        view.item = item
        view.service = service
        view.preview = preview
    }

    final class DragView: NSView, NSDraggingSource {
        var item: TrayItem?
        var service: TrayService?
        var preview: (TrayItem) -> Void = { _ in }
        private var mouseDownPoint: NSPoint?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) { mouseDownPoint = event.locationInWindow }

        override func mouseUp(with event: NSEvent) {
            guard mouseDownPoint != nil, let item, let service else { return }
            mouseDownPoint = nil
            if event.clickCount == 2 {
                service.open(item)
            } else {
                service.click(item, extends: !event.modifierFlags.isDisjoint(with: [.command, .shift]))
            }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start = mouseDownPoint, let item, let service,
                hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4
            else { return }
            mouseDownPoint = nil
            let origin = convert(event.locationInWindow, from: nil)
            let dragged = service.targets(for: item).compactMap { target -> NSDraggingItem? in
                guard let url = target.url else { return nil }
                return NSDraggingItem(pasteboardWriter: url as NSURL)
            }
            for (index, draggingItem) in dragged.enumerated() {
                let icon = (draggingItem.item as? URL).map {
                    NSWorkspace.shared.icon(forFile: $0.path(percentEncoded: false))
                }
                let offset = CGFloat(min(index, 4)) * 5
                draggingItem.setDraggingFrame(
                    NSRect(x: origin.x - 24 + offset, y: origin.y - 24 - offset, width: 48, height: 48), contents: icon)
            }
            guard !dragged.isEmpty else { return }
            beginDraggingSession(with: dragged, event: event, source: self)
        }

        /// Copy only: a move would let another app take the original away.
        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
            -> NSDragOperation
        { .copy }

        override func menu(for event: NSEvent) -> NSMenu? {
            guard let item, let service else { return nil }
            let targets = service.targets(for: item)
            let menu = NSMenu()
            if item.url != nil {
                menu.addAction("Quick Look") { [preview] in preview(item) }
                menu.addAction("Open") { service.open(item) }
                menu.addAction("Show in Finder") { service.reveal(targets) }
                menu.addAction("Copy") { service.copy(targets) }
                menu.addAction("AirDrop") { service.airDrop(targets) }
                menu.addItem(.separator())
            }
            menu.addAction(item.record.isPinned ? "Unpin" : "Pin") {
                Task { await service.setPinned(!item.record.isPinned, targets) }
            }
            menu.addAction("Remove from Tray") { Task { await service.remove(targets) } }
            return menu
        }
    }
}

extension NSMenu {
    fileprivate func addAction(_ title: String, run: @escaping () -> Void) {
        let action = MenuAction(run)
        let item = addItem(withTitle: title, action: #selector(MenuAction.fire), keyEquivalent: "")
        item.target = action
        // A menu item does not keep its target alive.
        item.representedObject = action
    }
}

private final class MenuAction: NSObject {
    private let run: () -> Void

    init(_ run: @escaping () -> Void) { self.run = run }

    @objc func fire() { run() }
}
