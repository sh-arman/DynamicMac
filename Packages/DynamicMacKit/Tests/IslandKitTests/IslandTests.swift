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
        let frame = layout.windowFrame(for: layout.size(.compact, hasStatus: false), phase: .compact)
        #expect(frame == Self.notched.notch)
    }

    @Test(arguments: [IslandPhase.compact, .notice, .expanded], [true, false])
    func staysOnItsDisplayAndCentered(_ phase: IslandPhase, hasStatus: Bool) {
        for display in [Self.notched, Self.external] {
            for prefersPill in [true, false] {
                let layout = IslandLayout(display: display, prefersPill: prefersPill)
                let frame = layout.windowFrame(for: layout.size(phase, hasStatus: hasStatus), phase: phase)
                #expect(display.frame.contains(frame))
                #expect(abs(frame.midX - display.frame.midX) <= 1)
            }
        }
    }

    @Test func fitsANarrowDisplay() {
        let small = Display(
            id: 3, key: "small", name: "Small", frame: CGRect(x: 0, y: 0, width: 640, height: 480), menuBarHeight: 24,
            notch: nil)
        let layout = IslandLayout(display: small, prefersPill: false)
        #expect(
            small.frame.contains(layout.windowFrame(for: layout.size(.expanded, hasStatus: true), phase: .expanded)))
    }

    @Test func hoverOpensAndLeavingCloses() {
        var machine = IslandMachine()
        machine.hoverSettled()
        #expect(machine.phase == .expanded)
        machine.pointerLeft()
        #expect(machine.phase == .compact)
    }

    @Test func openedByTheUserStaysOpen() {
        var machine = IslandMachine()
        machine.open()
        machine.pointerLeft()
        #expect(machine.phase == .expanded)
        machine.close()
        #expect(machine.phase == .compact)
    }

    @Test func noticeNeverInterruptsAnOpenIsland() {
        var machine = IslandMachine()
        let shown = machine.noticeArrived()
        #expect(shown)
        machine.noticeExpired()
        #expect(machine.phase == .compact)
        machine.open()
        let interrupted = machine.noticeArrived()
        #expect(!interrupted)
        machine.noticeExpired()
        #expect(machine.phase == .expanded)
    }

    @Test func dragOpensAndACanceledDragCloses() {
        var machine = IslandMachine()
        machine.dragEntered()
        machine.pointerLeft()
        #expect(machine.phase == .expanded)
        machine.dragEnded(dropped: false)
        #expect(machine.phase == .compact)

        machine.dragEntered()
        machine.dragEnded(dropped: true)
        #expect(machine.phase == .expanded)
        machine.pointerLeft()
        #expect(machine.phase == .compact)
    }

    @Test func canceledDragDoesNotCloseWhatTheUserOpened() {
        var machine = IslandMachine()
        machine.open()
        machine.dragEntered()
        machine.dragEnded(dropped: false)
        #expect(machine.phase == .expanded)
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
