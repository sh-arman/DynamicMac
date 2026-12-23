import Testing

@testable import IslandKit

struct IslandMachineTests {
    private typealias Event = IslandMachine.Event

    private func machine(after events: Event...) -> IslandMachine {
        var machine = IslandMachine()
        for event in events { machine.handle(event) }
        return machine
    }

    @Test func hoverOpensAndLeavingCloses() {
        var machine = machine(after: .pointerEntered(opens: true))
        #expect(machine.state == .hovering && machine.wait == .toOpen && !machine.isOpen)
        machine.handle(.waited)
        #expect(machine.state == .expanding && machine.wait == nil)
        machine.handle(.settled)
        #expect(machine.state == .expanded)
        machine.handle(.pointerLeft)
        #expect(machine.isOpen && machine.wait == .toClose)
        machine.handle(.waited)
        #expect(machine.state == .collapsing)
        machine.handle(.settled)
        #expect(machine.state == .idle)
    }

    @Test func passingOverDoesNotOpen() {
        #expect(machine(after: .pointerEntered(opens: true), .pointerLeft, .waited).state == .idle)
        #expect(machine(after: .pointerEntered(opens: false), .waited).state == .idle)
    }

    @Test func comingBackInTimeKeepsItOpen() {
        let machine = machine(
            after: .pointerEntered(opens: true), .waited, .pointerLeft, .pointerEntered(opens: true), .waited)
        #expect(machine.state == .expanding)
    }

    @Test func openedByTheUserStaysOpen() {
        var machine = machine(after: .opened, .settled, .pointerEntered(opens: true), .pointerLeft)
        #expect(machine.state == .expanded && machine.wait == nil)
        machine.handle(.clickedElsewhere)
        #expect(machine.state == .collapsing)
    }

    @Test func openedToShowSomethingClosesOnceThePointerIsElsewhere() {
        var preview = machine(after: .opened, .settled, .pointerEntered(opens: true), .released)
        #expect(preview.isOpen)
        #expect(preview.wait == nil)
        preview.handle(.pointerLeft)
        #expect(preview.wait == .toClose)
        #expect(machine(after: .opened, .settled, .pinToggled, .released).wait == nil)
    }

    @Test func pinnedStaysAfterAClickElsewhere() {
        var machine = machine(after: .opened, .settled, .pinToggled, .clickedElsewhere)
        #expect(machine.state == .pinned)
        machine.handle(.pinToggled)
        #expect(machine.state == .expanded && machine.isHeld)
        machine.handle(.pinToggled)
        machine.handle(.closed)
        #expect(machine.state == .collapsing && !machine.isPinned)
    }

    /// Closing with Escape while the pointer rests on the notch used to open the island again.
    @Test func afterEscapeThePointerMustLeaveFirst() {
        var machine = machine(after: .pointerEntered(opens: true), .waited, .settled, .closed, .settled)
        machine.handle(.pointerEntered(opens: true))
        #expect(machine.state == .idle)
        machine.handle(.pointerLeft)
        machine.handle(.pointerEntered(opens: true))
        #expect(machine.state == .hovering)
    }

    @Test func canBeReversedHalfway() {
        #expect(machine(after: .opened, .closed).state == .collapsing)
        #expect(machine(after: .opened, .closed, .opened).state == .expanding)
    }

    @Test func dragOpensAndACanceledDragCloses() {
        var machine = machine(after: .dragEntered, .settled, .pointerLeft, .clickedElsewhere)
        #expect(machine.state == .dragging && machine.wait == nil)
        machine.handle(.dragEnded(dropped: false))
        #expect(machine.state == .collapsing)

        machine.handle(.dragEntered)
        machine.handle(.dragEnded(dropped: true))
        #expect(machine.state == .expanded && machine.wait == .toClose)
    }

    @Test func canceledDragDoesNotCloseWhatTheUserOpened() {
        #expect(machine(after: .opened, .dragEntered, .dragEnded(dropped: false)).state == .expanded)
        #expect(machine(after: .opened, .pinToggled, .dragEntered, .dragEnded(dropped: false)).state == .pinned)
    }

    @Test func noticesNeedAClosedIsland() {
        var machine = machine(after: .activityChanged(.notice))
        #expect(machine.state == .active && machine.phase == .notice)
        machine.handle(.pointerEntered(opens: true))
        #expect(machine.state == .active)
        machine.handle(.opened)
        #expect(machine.phase == .expanded)
        machine.handle(.closed)
        #expect(machine.phase == .notice)
        machine.handle(.activityChanged(.none))
        machine.handle(.settled)
        #expect(machine.state == .idle && machine.phase == .compact)
    }

    @Test func noOrderOfEventsBreaksIt() {
        var generator = Generator(state: 42)
        let events: [Event] = [
            .pointerEntered(opens: true), .pointerEntered(opens: false), .pointerLeft, .opened, .closed,
            .clickedElsewhere, .pinToggled, .dragEntered, .dragEnded(dropped: true), .dragEnded(dropped: false),
            .activityChanged(.none), .activityChanged(.status), .activityChanged(.notice), .waited, .settled,
        ]
        var reached: Set<IslandMachine.State> = []
        for _ in 0..<1000 {
            var machine = IslandMachine()
            for _ in 0..<40 {
                machine.handle(events.randomElement(using: &generator)!)
                reached.insert(machine.state)
                #expect(machine.isOpen == (machine.phase == .expanded))
                if machine.state == .pinned { #expect(machine.isPinned) }
                if machine.state == .idle { #expect(machine.activity == .none) }
                if machine.state == .active { #expect(machine.activity != .none) }
            }
            // Whatever happened, closing works.
            for event in [Event.dragEnded(dropped: false), .closed, .pointerLeft, .settled] { machine.handle(event) }
            #expect(machine.state == .idle || machine.state == .active)
        }
        #expect(reached == Set(IslandMachine.State.allCases))
    }

    private struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 31)
        }
    }
}
