import AppKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI
import os

/// Runs the island on one display. Every change goes through `change`, which animates at most once.
@Observable
final class IslandController {
    struct Timing {
        /// Tests set these two. Otherwise the user's settings count.
        var hover: Duration?
        var collapse: Duration?
        /// Between two songs there is a moment without a status. The closed island waits before it gets narrow.
        var status = Duration.milliseconds(1500)
    }

    private struct Content: Equatable {
        var machine: IslandMachine
        var page: String?
        /// Whether Home shows the editor instead of the widgets.
        var isEditing: Bool
    }

    private(set) var machine = IslandMachine()
    private(set) var page: String?
    private(set) var isEditing = false
    private(set) var visibleSize: CGSize
    /// The size of the open island, also while it closes.
    private(set) var openSize: CGSize
    /// What the closed island shows, the one in front first. At most two fit.
    private(set) var activities: [IslandActivity] = []
    /// The last one stays, so that it can fade out.
    private(set) var notice: IslandNotice?
    /// Shown inside the open island. Other notices wait until it closes.
    private(set) var urgentNotice: IslandNotice?
    private(set) var layout: IslandLayout

    let registry: DropletRegistry
    let appearance: AppearanceSettings
    @ObservationIgnored let openSettings: () -> Void

    @ObservationIgnored let panel = IslandPanel()
    @ObservationIgnored private let host = IslandHostView()
    @ObservationIgnored private let notices: NoticeCenter
    @ObservationIgnored let settings: IslandSettings
    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private let drop: (NSPasteboard) -> Bool
    @ObservationIgnored private var waitTask: Task<Void, Never>?
    @ObservationIgnored private var statusTask: Task<Void, Never>?
    @ObservationIgnored private var clickMonitor: Any?
    @ObservationIgnored private var animationCount = 0
    /// The activity the user swiped to.
    @ObservationIgnored private var frontID: String?

    init(
        layout: IslandLayout, registry: DropletRegistry, settings: IslandSettings, appearance: AppearanceSettings,
        notices: NoticeCenter, timing: Timing = Timing(), openSettings: @escaping () -> Void,
        drop: @escaping (NSPasteboard) -> Bool
    ) {
        self.layout = layout
        self.registry = registry
        self.settings = settings
        self.appearance = appearance
        self.notices = notices
        self.timing = timing
        self.openSettings = openSettings
        self.drop = drop
        visibleSize = layout.size(.compact)
        openSize = layout.size(.expanded)
    }

    func show() {
        // swift-format-ignore
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { event in
            MainActor.assumeIsolated {
                let hit = event.window?.contentView?.hitTest(event.locationInWindow)
                let text =
                    "type \(event.type.rawValue) window \(type(of: event.window)) at \(NSEvent.mouseLocation) in \(event.locationInWindow) hit \(type(of: hit)) state \(self.machine.state) size \(self.visibleSize) active \(NSApp.isActive) key \(self.panel.isKeyWindow)"
                Logger(subsystem: "DIAG", category: "x").notice("\(text, privacy: .public)")
            }
            return event
        }
        host.show(IslandView(controller: self))
        host.onPointerMoved = { [weak self] in self?.checkPointer() }
        host.onSwipe = { [weak self] in self?.swiped($0) }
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
        panel.setFrame(layout.windowFrame, display: true)
        host.islandFrame = hoverFrame
        panel.orderFrontRegardless()
        observe()
        contentChanged()
    }

    func tearDown() {
        for task in [waitTask, statusTask] { task?.cancel() }
        stopWatchingClicks()
        // The view holds this controller, so the two would keep each other alive.
        for view in host.subviews { view.removeFromSuperview() }
        panel.contentView = nil
        panel.close()
    }

    /// Moves the island after a display changed. The window stays the same one, and an open island stays open.
    func place(_ layout: IslandLayout) {
        guard layout != self.layout || panel.frame != layout.windowFrame else { return }
        self.layout = layout
        panel.setFrame(layout.windowFrame, display: true)
        change()
        host.islandFrame = hoverFrame
    }

    func settingsChanged() {
        applySettings()
        contentChanged()
    }

    private func applySettings() {
        panel.appearance = appearance.keepsIslandDark ? NSAppearance(named: .darkAqua) : nil
        panel.collectionBehavior =
            settings.showsInFullScreen
            ? [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            : [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
    }

    // MARK: Events

    func open(page: String?) {
        change {
            if let page { ($0.page, $0.isEditing) = (page, false) }
            $0.machine.handle(.opened)
        }
    }

    /// Stays open while the user rearranges it.
    func edit() {
        change {
            ($0.page, $0.isEditing) = (nil, true)
            $0.machine.handle(.opened)
        }
    }

    func finishEditing() { change { $0.isEditing = false } }
    func select(_ page: String?) { change { $0.page = page } }
    func togglePin() { send(.pinToggled) }
    func close() { send(.closed) }

    /// Down opens, up folds, and sideways goes to the next tab or activity.
    func swiped(_ direction: SwipeDirection) {
        guard settings.usesSwipes else { return }
        switch direction {
        case .down: open(page: nil)
        case .up: if machine.phase == .notice { notices.dismiss() } else if !machine.isPinned { close() }
        case .left, .right:
            let step = direction == .left ? 1 : -1
            if machine.isOpen {
                let pages = [nil] + registry.pages.map { $0.info.id as String? }
                let index = (pages.firstIndex(of: page) ?? 0) + step
                if pages.indices.contains(index) { select(pages[index]) }
            } else if registry.activities.count > 1 {
                let ids = registry.activities.map(\.id)
                let index = (ids.firstIndex { $0 == activities.first?.id } ?? 0) + step + ids.count
                frontID = ids[index % ids.count]
                contentChanged()
            }
        }
    }

    func dragApproached() {
        guard machine.state != .dragging else { return }
        change {
            $0.isEditing = false
            if registry.pages.contains(where: { $0.info.id == Self.trayID }) { $0.page = Self.trayID }
            $0.machine.handle(.dragEntered)
        }
    }

    /// A drag that only came near and moved on never reaches the window, so AppKit does not report its end.
    func dragMoved(to point: CGPoint) {
        if !layout.frame(for: visibleSize).insetBy(dx: -40, dy: -40).contains(point) { dragEnded(dropped: false) }
    }

    func dragEnded(dropped: Bool) { send(.dragEnded(dropped: dropped)) }

    static let trayID = "tray"

    private func send(_ event: IslandMachine.Event) { change { $0.machine.handle(event) } }

    // MARK: Pointer

    /// A little larger than the island, so the very edge of the screen counts too.
    private var hoverFrame: CGRect { layout.frame(for: visibleSize).insetBy(dx: -2, dy: -2) }

    private var isPointerInside: Bool { hoverFrame.contains(NSEvent.mouseLocation) }

    private func checkPointer() {
        guard isPointerInside != machine.isPointerInside else { return }
        send(machine.isPointerInside ? .pointerLeft : .pointerEntered(opens: settings.opensOnHover))
    }

    /// A menu reaches past the island, and a drag inside it may too.
    private var isInUse: Bool { MenuTracker.isMenuOpen || NSEvent.pressedMouseButtons != 0 }

    private func startWaiting() {
        waitTask?.cancel()
        guard let wait = machine.wait else {
            // macOS reports when the pointer leaves. If it ever does not, the island must still close.
            guard machine.isOpen else { return }
            waitTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    if !Task.isCancelled { self?.checkPointer() }
                }
            }
            return
        }
        let delay =
            wait == .toOpen
            ? timing.hover ?? .seconds(min(max(settings.openDelay, 0), 2))
            : timing.collapse ?? .seconds(min(max(settings.closeDelay, 0), 10))
        waitTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            while !Task.isCancelled, wait == .toClose, self?.isInUse == true {
                try? await Task.sleep(for: .milliseconds(200))
            }
            guard !Task.isCancelled, let self else { return }
            // Cancels this task if the pointer is not where it was thought to be.
            checkPointer()
            if !Task.isCancelled { send(.waited) }
        }
    }

    /// Clicking anywhere else closes an island that is held open.
    private func watchClicksOutside() {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
            [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isPointerInside, !MenuTracker.isMenuOpen else { return }
                self.send(.clickedElsewhere)
            }
        }
    }

    private func stopWatchingClicks() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    // MARK: Changes

    /// Home is as tall as its cards, up to a limit. More of them scroll.
    private func contentHeight(_ content: Content) -> CGFloat {
        let notice = notices.current?.priority == .urgent ? IslandLayout.noticeHeight : 0
        if registry.pages.contains(where: { $0.info.id == content.page }) { return notice + IslandLayout.pageHeight }
        if content.isEditing { return notice + IslandLayout.editorHeight }
        let rows = WidgetGrid.rows(
            WidgetGrid.places(registry.widgets.map { registry.card(for: $0, rows: layout.metrics.rows) }))
        return notice + Spacing.medium
            + WidgetGrid.height(rows: min(max(rows, 2), layout.metrics.rows), spacing: settings.cardSpacing)
    }

    private func change(_ edit: (inout Content) -> Void = { _ in }) {
        defer {
            Logger(subsystem: "DIAG", category: "x").notice("now \(String(describing: self.machine), privacy: .public)")
        }
        let old = Content(machine: machine, page: page, isEditing: isEditing)
        var next = old
        edit(&next)
        let current = notices.current
        next.machine.handle(.activityChanged(current != nil ? .notice : activities.isEmpty ? .none : .status))
        // The editor closes together with the island, but not before it has faded out.
        if !next.machine.isOpen, next.machine.state != .collapsing { next.isEditing = false }
        var size = layout.size(
            next.machine.phase, side: CompactIsland.side(for: activities), contentHeight: contentHeight(next))
        // A small swell shows that the island has noticed the pointer.
        if next.machine.state == .hovering { (size.width, size.height) = (size.width + 12, size.height + 4) }
        let urgent = current?.priority == .urgent ? current : nil
        guard next != old || size != visibleSize || urgent != urgentNotice || (current != nil && current != notice)
        else { return }

        let update = {
            if self.machine != next.machine { self.machine = next.machine }
            if self.page != next.page { self.page = next.page }
            if self.isEditing != next.isEditing { self.isEditing = next.isEditing }
            if let current, current != self.notice { self.notice = current }
            if urgent != self.urgentNotice { self.urgentNotice = urgent }
            if self.visibleSize != size { self.visibleSize = size }
            if next.machine.isOpen, self.openSize != size { self.openSize = size }
        }
        if size != visibleSize || next.machine.phase != old.machine.phase {
            let motion = appearance.look.motion.reduced(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            animationCount += 1
            let count = animationCount
            withAnimation(motion.island(opens: size.height >= visibleSize.height, speed: settings.motionSpeed), update)
            { [weak self] in
                // An interrupted animation also ends, and only the last one counts.
                if self?.animationCount == count { self?.settled() }
            }
            host.islandFrame = hoverFrame
        } else {
            update()
        }

        let hasToggled = machine.isOpen != old.machine.isOpen
        if hasToggled || machine.wait != old.machine.wait { startWaiting() }
        guard hasToggled else { return }
        if machine.isOpen { watchClicksOutside() } else { stopWatchingClicks() }
        notices.advance()
    }

    private func settled() {
        send(.settled)
        checkPointer()
        // A click into a text field gave the island the keyboard. Leaving the screen is how a window hands it back.
        if !machine.isOpen, panel.isKeyWindow {
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }

    /// Follows the Droplets and the notices.
    private func observe() {
        withObservationTracking {
            _ = registry.activities
            _ = registry.enabledIDs
            _ = registry.columns
            _ = registry.order
            _ = notices.current
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.panel.contentView != nil else { return }
                self.observe()
                self.contentChanged()
            }
        }
    }

    private func contentChanged() {
        guard panel.contentView != nil else { return }
        statusTask?.cancel()
        let all = registry.activities
        let front = all.first { $0.id == frontID }
        let shown = Array(
            ((front.map { [$0] } ?? []) + all.filter { $0.id != front?.id }).prefix(
                min(max(settings.activityCount, 0), 2)))
        if shown.isEmpty, !activities.isEmpty {
            statusTask = Task { [weak self, timing] in
                try? await Task.sleep(for: timing.status)
                if !Task.isCancelled { self?.show([]) }
            }
        } else {
            show(shown)
        }
    }

    private func show(_ new: [IslandActivity]) {
        if new.map(\.id) != activities.map(\.id) {
            withAnimation(appearance.look.motion.quick) { activities = new }
        } else if new != activities {
            activities = new
        }
        change()
    }
}

extension IslandSettings {
    var cardSpacing: CGFloat {
        min(max(values.spacing, IslandMetrics.spacings.lowerBound), IslandMetrics.spacings.upperBound)
    }
    var motionSpeed: Double { min(max(values.speed, 0.4), 2.5) }
}

extension DropletRegistry {
    func card(for droplet: any Droplet, rows: Int) -> WidgetGrid.Card {
        WidgetGrid.Card(droplet.info, columns: columns[droplet.info.id] ?? 1, rows: rows)
    }
}
