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
        #expect(layout.frame(for: layout.size(.compact)) == Self.notched.notch)
    }

    @Test(arguments: [IslandPhase.compact, .notice, .expanded], [0, 44, 88])
    func staysInsideItsWindowAndCentered(_ phase: IslandPhase, side: CGFloat) {
        for display in [Self.notched, Self.external, Self.oddNotch] {
            for prefersPill in [true, false] {
                let layout = IslandLayout(display: display, prefersPill: prefersPill)
                let window = layout.windowFrame
                let height = IslandLayout.editorHeight + IslandLayout.noticeHeight
                let frame = layout.frame(for: layout.size(phase, side: side, contentHeight: height))
                #expect(window.contains(frame.insetBy(dx: -IslandLayout.flare, dy: 0)))
                #expect(display.frame.contains(window))
                #expect(frame.midX == window.midX)
                // macOS rounds windows to whole points, which would move the island against the notch.
                #expect(window == window.integral)
            }
        }
    }

    @Test func everySizeAndPlaceStaysOnTheDisplay() {
        for display in [Self.notched, Self.external, Self.oddNotch] {
            for prefersPill in [true, false] {
                for alignment in IslandAlignment.allCases {
                    for (width, rows, offset) in [(560, 2, 0), (960, 6, 60), (-5, 99, .infinity)]
                        as [(Double, Int, Double)]
                    {
                        let layout = IslandLayout(
                            display: display, prefersPill: prefersPill,
                            metrics: IslandMetrics(width: width, rows: rows, offset: offset, alignment: alignment))
                        #expect(display.frame.contains(layout.windowFrame))
                        #expect(layout.windowFrame == layout.windowFrame.integral)
                        let height = WidgetGrid.height(units: 2 * layout.metrics.rows, spacing: 14) + 24
                        for phase in [IslandPhase.compact, .notice, .expanded] {
                            let frame = layout.frame(for: layout.size(phase, side: 88, contentHeight: height))
                            #expect(layout.windowFrame.contains(frame))
                        }
                        // The notch cannot move, so the island in it does not either.
                        if layout.usesNotch {
                            #expect(layout.frame(for: layout.size(.compact)) == display.notch)
                        }
                    }
                }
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

    @Test func cardsFillTheGrid() {
        typealias Card = WidgetGrid.Card
        #expect(WidgetGrid.units(WidgetGrid.places([])) == 0)
        // Timer, calendar, player, battery, stay awake.
        let places = WidgetGrid.places([
            Card(columns: 1, units: 4), Card(columns: 2, units: 4), Card(columns: 2, units: 4),
            Card(columns: 1, units: 2), Card(columns: 1, units: 2),
        ])
        #expect(
            places.map { SIMD2($0.column, $0.row) } == [
                SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 4), SIMD2(2, 4), SIMD2(2, 6),
            ])
        #expect(WidgetGrid.units(places) == 8)
        // The last card uses the rest of its row.
        #expect(WidgetGrid.places([Card(columns: 1, units: 1)])[0].card == Card(columns: 3, units: 1))

        for count in 1...9 {
            for seed in 0..<64 {
                let cards = (0..<count).map { Card(columns: 1 + (seed >> $0) % 2, units: 1 + (seed * 7 >> $0) % 5) }
                let places = WidgetGrid.places(cards)
                let cells = places.flatMap { place in
                    (0..<place.card.columns * place.card.units).map {
                        SIMD2(place.column + $0 % place.card.columns, place.row + $0 / place.card.columns)
                    }
                }
                #expect(Set(cells).count == cells.count, "\(cards)")
                #expect(zip(cards, places).allSatisfy { $0.columns <= $1.card.columns && $0.units <= $1.card.units })
                #expect(places.allSatisfy { $0.column + $0.card.columns <= WidgetGrid.columns })
            }
        }
    }

    @Test func theOriginalArrangementHasNoGaps() {
        typealias Card = WidgetGrid.Card
        // Player, calendar, system, timer, battery.
        let cards = [8, 4, 4, 4, 2].map { Card(columns: 1, units: $0) }
        let places = WidgetGrid.places(cards)
        // The last one takes the place below it too.
        #expect(places.map(\.card.units) == [8, 4, 4, 4, 4] && places.allSatisfy { $0.card.columns == 1 })
        #expect(
            places.map { SIMD2($0.column, $0.row) } == [
                SIMD2(0, 0), SIMD2(1, 0), SIMD2(2, 0), SIMD2(1, 4), SIMD2(2, 4),
            ])
    }

    /// Calendar, mail and system, as in the picture the layout was made for.
    @Test func aFlatCardLeavesTheRoomToMail() {
        typealias Card = WidgetGrid.Card
        let places = WidgetGrid.places([
            Card(columns: 1, units: 8), Card(columns: 2, units: 4), Card(columns: 2, units: 3),
        ])
        #expect(places.map(\.card.units) == [8, 5, 3])
        #expect(places.map { SIMD2($0.column, $0.row) } == [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 5)])
        // Whatever the spacing, two units are as tall as a row.
        for spacing in [4, 10, 14] as [CGFloat] {
            #expect(WidgetGrid.height(units: 2, spacing: spacing) == WidgetGrid.row)
            #expect(WidgetGrid.height(units: 8, spacing: spacing) == 4 * WidgetGrid.row + 3 * spacing)
        }
    }

    @Test func theShapeStaysInsideItsFrame() {
        let frame = CGRect(x: 0, y: 0, width: 300, height: 120)
        for flare in [-3, 0, 6, 14, 400] as [CGFloat] {
            for radius in [-2, 0, 10, 28, 500] as [CGFloat] {
                let path = IslandShape(topRadius: radius, bottomRadius: radius, flare: flare).path(in: frame)
                #expect(frame.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect))
            }
        }
        let shape = IslandShape(topRadius: 0, bottomRadius: 28, flare: 14).path(in: frame)
        // The curve at the top bends outward, so its corner is empty.
        #expect(!shape.contains(CGPoint(x: 3, y: 12)))
        #expect(shape.contains(CGPoint(x: 15, y: 1)))
        #expect(shape.contains(CGPoint(x: 15, y: 60)))
    }
}
