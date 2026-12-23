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
        guard safeTop > 0, let left, let right, right.minX > left.maxX else { return nil }
        return CGRect(x: left.maxX, y: frame.maxY - safeTop, width: right.minX - left.maxX, height: safeTop)
    }
}

nonisolated enum IslandPhase: Equatable, Sendable {
    case compact, notice, expanded
}

/// Sizes and positions for one display, in AppKit screen coordinates.
nonisolated struct IslandLayout: Equatable, Sendable {
    static let pageHeight: CGFloat = 264
    static let widgetHeight: CGFloat = 116
    static let editorHeight: CGFloat = 330
    static let sideWidth: CGFloat = 76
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

    func size(_ phase: IslandPhase, hasStatus: Bool, contentHeight: CGFloat = pageHeight) -> CGSize {
        let limit = display.frame.width - 2 * Self.margin
        switch phase {
        case .compact:
            let idleWidth = usesNotch ? notchWidth : 96
            return CGSize(width: hasStatus ? idleWidth + 2 * Self.sideWidth : idleWidth, height: headerHeight)
        case .notice:
            return CGSize(width: min(max(notchWidth + 180, 420), limit), height: headerHeight + 84)
        case .expanded:
            return CGSize(width: min(max(notchWidth + 500, 720), limit), height: headerHeight + contentHeight)
        }
    }

    func frame(for size: CGSize) -> CGRect {
        let centerX = usesNotch ? display.notch?.midX ?? display.frame.midX : display.frame.midX
        let top = display.frame.maxY - (usesNotch ? 0 : 3)
        return CGRect(
            x: (centerX - size.width / 2).rounded(), y: top - size.height, width: size.width, height: size.height)
    }

    /// The window for a visible size. The closed island gets no margin, so it never blocks the menu bar beside it.
    func windowFrame(for size: CGSize, phase: IslandPhase) -> CGRect {
        var frame = frame(for: size)
        guard phase != .compact else { return frame }
        frame = frame.insetBy(dx: -Self.margin, dy: 0)
        frame.origin.y -= Self.margin
        frame.size.height += Self.margin
        return frame
    }

    /// Where a dragged file makes the island open early.
    var dragZone: CGRect {
        frame(for: CGSize(width: 420, height: headerHeight + 70))
    }
}
