import AppKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI

/// Runs the island on one display.
@Observable
final class IslandController {
    private(set) var machine = IslandMachine()
    private(set) var visibleSize: CGSize
    private(set) var notice: IslandNotice?
    var page: String? { didSet { if page != oldValue { apply(machine) } } }
    /// Whether Home shows the editor instead of the widgets.
    var isEditing = false { didSet { if isEditing != oldValue { apply(machine) } } }

    let layout: IslandLayout
    let registry: DropletRegistry
    let appearance: AppearanceSettings
    @ObservationIgnored let openSettings: () -> Void

    @ObservationIgnored private let panel = IslandPanel()
    @ObservationIgnored private let settings: IslandSettings
    @ObservationIgnored private let drop: (NSPasteboard) -> Bool
    @ObservationIgnored private var resizeTask: Task<Void, Never>?
    @ObservationIgnored private var pointerTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var clickMonitor: Any?

    init(
        layout: IslandLayout, registry: DropletRegistry, settings: IslandSettings, appearance: AppearanceSettings,
        openSettings: @escaping () -> Void, drop: @escaping (NSPasteboard) -> Bool
    ) {
        self.layout = layout
        self.registry = registry
        self.settings = settings
        self.appearance = appearance
        self.openSettings = openSettings
        self.drop = drop
        visibleSize = layout.size(.compact, hasStatus: registry.status != nil)
    }

    func show() {
        let host = IslandHostView(content: IslandView(controller: self))
        host.onPointerEntered = { [weak self] in self?.pointerEntered() }
        host.onDragEntered = { [weak self] in self?.dragApproached() }
        host.onDragExited = { [weak self] in self?.dragEnded(dropped: false) }
        host.onDrop = { [weak self] pasteboard in
            guard let self else { return false }
            let accepted = drop(pasteboard)
            dragEnded(dropped: accepted)
            return accepted
        }
        panel.contentView = host
        panel.onCancel = { [weak self] in self?.close() }
        applySettings()
        panel.setFrame(layout.windowFrame(for: visibleSize, phase: .compact), display: true)
        panel.orderFrontRegardless()
        observeStatus()
    }

    func tearDown() {
        for task in [resizeTask, pointerTask, noticeTask] { task?.cancel() }
        stopWatchingClicks()
        panel.contentView = nil
        panel.close()
    }

    func applySettings() {
        panel.appearance = appearance.keepsIslandDark ? NSAppearance(named: .darkAqua) : nil
        panel.collectionBehavior =
            settings.showsInFullScreen
            ? [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            : [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
    }

    // MARK: Events

    func open(page: String?) {
        if let page { self.page = page }
        change { $0.open() }
    }

    /// Stays open while the user rearranges it.
    func edit() {
        page = nil
        isEditing = true
        change { $0.open() }
    }

    func close() {
        panel.resignKey()
        change { $0.close() }
    }

    func show(_ notice: IslandNotice) {
        var next = machine
        guard next.noticeArrived() else { return }
        self.notice = notice
        change { $0 = next }
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: notice.duration)
            // Stay while the pointer is over the buttons.
            while !Task.isCancelled, self?.isPointerInside == true { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            self?.change { $0.noticeExpired() }
        }
    }

    func dragApproached() {
        isEditing = false
        page = registry.pages.first { $0.info.id == Self.trayID }?.info.id ?? page
        change { $0.dragEntered() }
    }

    /// A drag that only came near and moved on never reaches the window, so AppKit does not report its end.
    func dragMoved(to point: CGPoint) {
        if !layout.frame(for: visibleSize).insetBy(dx: -40, dy: -40).contains(point) { dragEnded(dropped: false) }
    }

    func dragEnded(dropped: Bool) {
        change { $0.dragEnded(dropped: dropped) }
    }

    static let trayID = "tray"

    private func pointerEntered() {
        guard settings.opensOnHover, machine.phase == .compact else { return }
        pointerTask?.cancel()
        pointerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled, let self, isPointerInside else { return }
            change { $0.hoverSettled() }
        }
    }

    /// macOS does not reliably report leaving a window that is changing size, so check while open.
    private func closeWhenPointerLeaves() {
        pointerTask?.cancel()
        pointerTask = Task { [weak self] in
            var checksOutside = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let self, machine.phase == .expanded else { return }
                checksOutside = isPointerInside || MenuTracker.isMenuOpen ? 0 : checksOutside + 1
                if checksOutside >= 2 { change { $0.pointerLeft() } }
            }
        }
    }

    private var isPointerInside: Bool {
        layout.frame(for: visibleSize).insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation)
    }

    /// Clicking anywhere else closes an island that is held open.
    private func watchClicksOutside() {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
            [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isPointerInside, !MenuTracker.isMenuOpen else { return }
                self.close()
            }
        }
    }

    private func stopWatchingClicks() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    // MARK: Transitions

    private func change(_ update: (inout IslandMachine) -> Void) {
        var next = machine
        update(&next)
        let phaseChanged = next.phase != machine.phase
        apply(next)
        guard phaseChanged else { return }
        if next.phase == .expanded {
            closeWhenPointerLeaves()
            watchClicksOutside()
        } else {
            stopWatchingClicks()
            isEditing = false
        }
        if next.phase != .notice { noticeTask?.cancel() }
    }

    /// Home is as tall as its widgets, up to two rows. More rows scroll.
    private var contentHeight: CGFloat {
        if registry.pages.contains(where: { $0.info.id == page }) { return IslandLayout.pageHeight }
        if isEditing { return IslandLayout.editorHeight }
        let rows = WidgetGrid.rows(registry.widgets.map { registry.span(of: $0) }).count
        return 2 * Spacing.medium
            + WidgetGrid.height(
                rows: min(max(rows, 1), 2), rowHeight: IslandLayout.widgetHeight, spacing: Spacing.small)
    }

    private func apply(_ next: IslandMachine) {
        let size = layout.size(next.phase, hasStatus: registry.status != nil, contentHeight: contentHeight)
        guard next != machine || size != visibleSize else { return }
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        // Give the content room first, animate inside it, then trim the window to what is visible.
        let union = CGSize(width: max(size.width, visibleSize.width), height: max(size.height, visibleSize.height))
        let roomiest: IslandPhase = next.phase == .compact ? machine.phase : next.phase
        panel.setFrame(layout.windowFrame(for: union, phase: roomiest), display: true)
        withAnimation(Motion.island(reduced: reduced)) {
            machine = next
            visibleSize = size
        }
        resizeTask?.cancel()
        resizeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(reduced ? 180 : 520))
            guard !Task.isCancelled, let self else { return }
            panel.setFrame(layout.windowFrame(for: visibleSize, phase: machine.phase), display: true)
        }
    }

    /// Widens or narrows the closed island as Droplets gain or lose something to say.
    private func observeStatus() {
        withObservationTracking {
            _ = registry.status
            _ = registry.enabledIDs
            _ = registry.wideIDs
            _ = registry.order
        } onChange: { [weak self] in
            Task { @MainActor in self?.statusChanged() }
        }
    }

    private func statusChanged() {
        guard panel.contentView != nil else { return }
        apply(machine)
        observeStatus()
    }
}

extension DropletRegistry {
    func span(of droplet: any Droplet) -> Int { wideIDs.contains(droplet.info.id) ? 2 : 1 }
}
