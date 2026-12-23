/// The only place that decides whether the island is open. Events go in, and everything else follows from the result.
nonisolated struct IslandMachine: Equatable, Sendable {
    enum State: CaseIterable, Sendable {
        /// Closed, with nothing to say.
        case idle
        /// Closed, with a status or a notice.
        case active
        /// The pointer rests on the closed island.
        case hovering
        case expanding, expanded
        /// Open until the user unpins or closes it.
        case pinned
        /// Open for a file.
        case dragging
        case collapsing
    }

    /// What the closed island has to say.
    enum Activity: Sendable { case none, status, notice }

    enum Event: Equatable, Sendable {
        case pointerEntered(opens: Bool)
        case pointerLeft
        /// A click on the island, a shortcut or a command.
        case opened
        /// It was opened only to show something, and that is done.
        case released
        /// Escape, the close button or a command.
        case closed
        case clickedElsewhere
        case pinToggled
        case dragEntered
        case dragEnded(dropped: Bool)
        case activityChanged(Activity)
        /// The time for `wait` has passed.
        case waited
        /// The animation has come to rest.
        case settled
    }

    enum Wait: Sendable { case toOpen, toClose }

    private(set) var state = State.idle
    private(set) var activity = Activity.none
    private(set) var isPointerInside = false
    /// Opened on purpose, so leaving with the pointer does not close it.
    private(set) var isHeld = false
    private(set) var isPinned = false
    /// After Escape the pointer may still rest on the notch. It must leave before it can open the island again.
    private var isArmed = true

    var isOpen: Bool {
        switch state {
        case .expanding, .expanded, .pinned, .dragging: true
        case .idle, .active, .hovering, .collapsing: false
        }
    }

    var phase: IslandPhase { isOpen ? .expanded : activity == .notice ? .notice : .compact }

    /// What happens next if nothing else does.
    var wait: Wait? {
        switch state {
        case .hovering: .toOpen
        case .expanding, .expanded: isHeld || isPointerInside ? nil : .toClose
        default: nil
        }
    }

    mutating func handle(_ event: Event) {
        switch event {
        case .pointerEntered(let opens):
            isPointerInside = true
            // A notice has buttons, so it stays as it is under the pointer.
            guard opens, isArmed, !isOpen, activity != .notice else { return }
            state = .hovering
        case .pointerLeft:
            isPointerInside = false
            isArmed = true
            if state == .hovering { state = resting }
        case .opened:
            isHeld = true
            if !isOpen { state = .expanding }
        case .released:
            if !isPinned { isHeld = false }
        case .closed:
            guard isOpen else { return }
            isArmed = !isPointerInside
            collapse()
        case .clickedElsewhere:
            if isOpen, !isPinned, state != .dragging { collapse() }
        case .pinToggled:
            guard isOpen else { return }
            isPinned.toggle()
            isHeld = true
            if state != .dragging { state = isPinned ? .pinned : .expanded }
        case .dragEntered:
            state = .dragging
        case .dragEnded(let dropped):
            guard state == .dragging else { return }
            // After a drop it stays open until the pointer leaves, so the user sees the result.
            if isPinned { state = .pinned } else if isHeld || dropped { state = .expanded } else { collapse() }
        case .activityChanged(let new):
            activity = new
            if state == .idle || state == .active || (state == .hovering && new == .notice) { state = resting }
        case .waited:
            switch wait {
            case .toOpen: state = .expanding
            case .toClose: collapse()
            case nil: break
            }
        case .settled:
            if state == .expanding { state = .expanded }
            if state == .collapsing { state = resting }
        }
    }

    private var resting: State { activity == .none ? .idle : .active }

    private mutating func collapse() {
        state = .collapsing
        isHeld = false
        isPinned = false
    }
}
