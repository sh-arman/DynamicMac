/// Decides what the island shows. Order of importance: a file drag, what the user opened, a notice, the closed state.
nonisolated struct IslandMachine: Equatable, Sendable {
    private(set) var phase = IslandPhase.compact
    private(set) var isDragging = false
    /// Opened by a click or shortcut, so it stays until the user closes it.
    private(set) var isHeldOpen = false

    mutating func hoverSettled() {
        if phase == .compact { phase = .expanded }
    }

    mutating func pointerLeft() {
        guard phase == .expanded, !isHeldOpen, !isDragging else { return }
        phase = .compact
    }

    mutating func open() {
        phase = .expanded
        isHeldOpen = true
    }

    mutating func close() {
        self = IslandMachine()
    }

    mutating func dragEntered() {
        isDragging = true
        phase = .expanded
    }

    /// After a drop the island stays open until the pointer leaves, so the user sees the result.
    mutating func dragEnded(dropped: Bool) {
        guard isDragging else { return }
        isDragging = false
        if !dropped, !isHeldOpen { phase = .compact }
    }

    /// Returns `false` when something more important is showing.
    mutating func noticeArrived() -> Bool {
        guard phase != .expanded else { return false }
        phase = .notice
        return true
    }

    mutating func noticeExpired() {
        if phase == .notice { phase = .compact }
    }
}
