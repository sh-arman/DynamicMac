import AppKit
import DropletKit
import Testing

@testable import IslandKit

struct IslandTests {
    private static let notched = Display(
        id: 1, key: "built-in", name: "Built-in", frame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
        menuBarHeight: 33,
        notch: CGRect(x: 771, y: 1085, width: 186, height: 32))
    /// Placed to the left of the main display, so its coordinates are negative.
    private static let external = Display(
        id: 2, key: "external", name: "External", frame: CGRect(x: -1920, y: 200, width: 1920, height: 1080),
        menuBarHeight: 24, notch: nil)

    /// The notch of a 16-inch MacBook Pro ends at half a point. The middle here is also between two points.
    private static let oddNotch = Display(
        id: 4, key: "odd", name: "Odd", frame: CGRect(x: 0, y: 0, width: 1497, height: 967), menuBarHeight: 28,
        notch: CGRect(x: 668, y: 939.5, width: 161, height: 27.5))

    @Test func findsTheNotchBetweenTheClearAreas() {
        let frame = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let notch = Display.notch(
            in: frame, safeTop: 32, left: CGRect(x: 0, y: 1085, width: 771, height: 32),
            right: CGRect(x: 957, y: 1085, width: 771, height: 32))
        #expect(notch == CGRect(x: 771, y: 1085, width: 186, height: 32))
        #expect(Display.notch(in: frame, safeTop: 0, left: nil, right: nil) == nil)
    }

    @Test func closedIslandCoversOnlyTheNotch() {
        let layout = IslandLayout(display: Self.notched, prefersPill: false)
        #expect(layout.frame(for: layout.size(.compact, hasStatus: false)) == Self.notched.notch)
    }

    @Test(arguments: [IslandPhase.compact, .notice, .expanded], [true, false])
    func staysInsideItsWindowAndCentered(_ phase: IslandPhase, hasStatus: Bool) {
        for display in [Self.notched, Self.external, Self.oddNotch] {
            for prefersPill in [true, false] {
                let layout = IslandLayout(display: display, prefersPill: prefersPill)
                let window = layout.windowFrame
                let height = IslandLayout.editorHeight + IslandLayout.noticeHeight
                let frame = layout.frame(for: layout.size(phase, hasStatus: hasStatus, contentHeight: height))
                #expect(window.contains(frame))
                #expect(display.frame.contains(window))
                #expect(frame.midX == window.midX)
                // macOS rounds windows to whole points, which would move the island against the notch.
                #expect(window == window.integral)
            }
        }
    }

    @Test func fitsANarrowDisplay() {
        let small = Display(
            id: 3, key: "small", name: "Small", frame: CGRect(x: 0, y: 0, width: 640, height: 480), menuBarHeight: 24,
            notch: nil)
        let layout = IslandLayout(display: small, prefersPill: false)
        #expect(small.frame.contains(layout.windowFrame))
    }

    @Test func panelNeverActivatesTheApp() {
        let panel = IslandPanel()
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(!panel.canBecomeMain)
        let frame = CGRect(x: 0, y: 5000, width: 10, height: 10)
        #expect(panel.constrainFrameRect(frame, to: nil) == frame)
    }

    @Test func widgetsFillRowsOfThreeColumns() {
        #expect(WidgetGrid.rows([]).isEmpty)
        #expect(WidgetGrid.rows([2, 1, 1, 1, 2]) == [0..<2, 2..<4, 4..<5])
        #expect(WidgetGrid.rows([1, 1, 1]) == [0..<3])
    }
}
