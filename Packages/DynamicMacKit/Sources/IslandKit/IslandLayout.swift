import CoreGraphics

/// The facts about a display that the island needs. Rebuilt whenever displays change.
nonisolated struct Display: Equatable, Sendable {
    let id: UInt32
    /// Stays the same when the display is unplugged and plugged in again.
    let key: String
    let name: String
    let frame: CGRect
    let menuBarHeight: CGFloat
    let notch: CGRect?

    /// The notch is the gap between the two areas macOS keeps clear beside it.
    static func notch(in frame: CGRect, safeTop: CGFloat, left: CGRect?, right: CGRect?) -> CGRect? {
        guard safeTop > 0, let left, let right, right.minX > left.maxX else {
            return CGRect(x: frame.midX - 80, y: frame.maxY - 28, width: 160, height: 28)
        }
        return CGRect(x: left.maxX, y: frame.maxY - safeTop, width: right.minX - left.maxX, height: safeTop)
    }
}

nonisolated enum IslandPhase: Equatable, Sendable {
    case compact, notice, expanded
}

/// Sizes and positions for one display, in AppKit screen coordinates.
nonisolated struct IslandLayout: Equatable, Sendable {
    static let pageHeight: CGFloat = 264
    static let editorHeight: CGFloat = 330
    /// What an urgent notice adds to the open island.
    static let noticeHeight: CGFloat = 60
    /// The curve that leads from the open island into the top edge of the screen.
    static let flare: CGFloat = 14
    /// Room around the open island for its shadow and the spring's overshoot.
    static let margin: CGFloat = 24

    let display: Display
    /// Whether the island grows out of the notch. Otherwise it is a floating pill.
    let usesNotch: Bool

    init(display: Display, prefersPill: Bool) {
        self.display = display
        usesNotch = display.notch != nil && !prefersPill
    }

    /// The height of the strip that the notch or the menu bar takes up.
    var headerHeight: CGFloat {
        if usesNotch, let notch = display.notch { return notch.height }
        return min(max(display.menuBarHeight - 6, 22), 30)
    }

    /// The width content must keep clear in the header.
    var notchWidth: CGFloat { usesNotch ? display.notch?.width ?? 0 : 0 }

    func size(_ phase: IslandPhase, side: CGFloat = 0, contentHeight: CGFloat = pageHeight) -> CGSize {
        let limit = display.frame.width - 2 * Self.margin
        switch phase {
        case .compact:
            let idleWidth = usesNotch ? notchWidth : 96
            return CGSize(width: idleWidth + 2 * side, height: headerHeight)
        case .notice:
            return CGSize(width: min(max(notchWidth + 180, 420), limit), height: headerHeight + 84)
        case .expanded:
            return CGSize(width: min(max(notchWidth + 500, 720), limit), height: headerHeight + contentHeight)
        }
    }

    /// The middle of the notch, or of the display.
    private var centerX: CGFloat { usesNotch ? display.notch?.midX ?? display.frame.midX : display.frame.midX }

    func frame(for size: CGSize) -> CGRect {
        let top = display.frame.maxY - topInset
        return CGRect(x: centerX - size.width / 2, y: top - size.height, width: size.width, height: size.height)
    }

    /// The window has room for the largest island and never changes, so nothing can jump while the island moves.
    /// Where nothing is drawn, clicks go to whatever is below.
    var windowFrame: CGRect {
        let tallest = max(Self.pageHeight, Self.editorHeight) + Self.noticeHeight
        let island = frame(for: size(.expanded, contentHeight: tallest))
        let left = (island.minX - Self.margin).rounded(.down)
        let bottom = max(island.minY - Self.margin, display.frame.minY).rounded(.down)
        // Whole points on the left and the same distance on the right keep the island exactly in the middle.
        return CGRect(x: left, y: bottom, width: 2 * (centerX - left), height: display.frame.maxY - bottom)
    }

    /// The gap between the top of the window and the island.
    var topInset: CGFloat { usesNotch ? 0 : 3 }

    /// Where a dragged file makes the island open early.
    var dragZone: CGRect {
        frame(for: CGSize(width: 420, height: headerHeight + 70))
    }
}
