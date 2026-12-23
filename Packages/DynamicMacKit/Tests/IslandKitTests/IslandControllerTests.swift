import AppKit
import DesignSystem
import DropletKit
import SwiftUI
import Testing

@testable import IslandKit

@MainActor
struct IslandControllerTests {
    /// Far below the screen, so neither the real pointer nor the person at the Mac is involved.
    private static func display(menuBarHeight: CGFloat = 24, x: CGFloat = 0) -> Display {
        Display(
            id: 9, key: "test", name: "Test", frame: CGRect(x: x, y: -9000, width: 1440, height: 900),
            menuBarHeight: menuBarHeight, notch: nil)
    }

    private final class FakeDroplet: Droplet {
        let info: DropletInfo
        var status: CompactStatus?

        init(_ id: String = "fake", placement: DropletInfo.Placement = .widget, importance: Int? = nil) {
            info = DropletInfo(id: id, name: id, symbol: "star", summary: "", placement: placement)
            status = importance.map { CompactStatus(symbol: "star", text: id, tint: .pink, importance: $0) }
        }

        func start() {}
        func stop() {}
        func makeView() -> AnyView { AnyView(Text("Fake")) }
    }

    private let notices = NoticeCenter(
        settings: NoticeSettings(defaults: UserDefaults(suiteName: "Notices.\(UUID().uuidString)")!), play: { _ in })

    private func controller(
        _ droplets: [FakeDroplet] = [FakeDroplet()], timing: IslandController.Timing = .init()
    ) throws -> IslandController {
        let defaults = try #require(UserDefaults(suiteName: "IslandControllerTests.\(UUID().uuidString)"))
        let controller = IslandController(
            layout: IslandLayout(display: Self.display(), prefersPill: false),
            registry: DropletRegistry(droplets, defaults: defaults),
            settings: IslandSettings(defaults: defaults),
            appearance: AppearanceSettings(defaults: defaults), notices: notices, timing: timing, openSettings: {},
            drop: { _ in true })
        notices.showsOnlyUrgent = { [weak controller] in controller?.machine.isOpen ?? false }
        return controller
    }

    private func notice(_ priority: IslandNotice.Priority, expires: Date? = nil) -> IslandNotice {
        IslandNotice(duration: .milliseconds(80), priority: priority, expires: expires) { AnyView(Text("Notice")) }
    }

    private func wait(for condition: () -> Bool) async {
        for _ in 0..<150 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(condition())
    }

    @Test func aNoticeThatIsDoneLeavesEarly() async {
        var isDone = false
        notices.post(
            IslandNotice(duration: .seconds(60), priority: .urgent, isDone: { isDone }) { AnyView(Text("Notice")) })
        try? await Task.sleep(for: .milliseconds(400))
        #expect(notices.current != nil)
        isDone = true
        await wait { notices.current == nil }
    }

    @Test func openingAHundredTimesNeverTouchesTheWindow() throws {
        let controller = try controller()
        controller.show()
        defer { controller.tearDown() }
        let (number, frame, subviews) = (
            controller.panel.windowNumber, controller.panel.frame, controller.panel.contentView?.subviews.count
        )
        for turn in 0..<100 {
            controller.open(page: nil)
            #expect(controller.machine.isOpen)
            if turn % 3 == 0 { controller.edit() }
            controller.close()
            #expect(!controller.machine.isOpen)
        }
        #expect(controller.panel.windowNumber == number)
        #expect(controller.panel.frame == frame)
        #expect(controller.panel.contentView?.subviews.count == subviews)
    }

    @Test func nothingIsLeftAfterwards() async throws {
        weak var released: IslandController?
        weak var panel: IslandPanel?
        do {
            let controller = try controller()
            (released, panel) = (controller, controller.panel)
            controller.show()
            controller.open(page: nil)
            controller.tearDown()
        }
        await wait { released == nil && panel == nil }
    }

    @Test func twoActivitiesShareTheClosedIsland() throws {
        let controller = try controller([
            FakeDroplet("mail", importance: 0), FakeDroplet("music", importance: 1),
            FakeDroplet("timer", importance: 2),
        ])
        controller.show()
        defer { controller.tearDown() }
        #expect(controller.machine.state == .active)
        #expect(controller.activities.map(\.id) == ["timer", "music"])
        #expect(controller.visibleSize.width == controller.layout.size(.compact).width + 2 * 88)
        controller.swiped(.left)
        #expect(controller.activities.map(\.id) == ["music", "timer"])
        controller.swiped(.left)
        #expect(controller.activities.map(\.id) == ["mail", "timer"])
        controller.swiped(.left)
        #expect(controller.activities.first?.id == "timer")
    }

    @Test func settingsReachTheOpenIsland() async throws {
        let controller = try controller(["a", "b", "c", "d", "e", "f", "g"].map { FakeDroplet($0) })
        controller.show()
        defer { controller.tearDown() }
        controller.open(page: nil)
        let tall = controller.visibleSize.height
        controller.settings.rows = 2
        controller.settings.spacing = 14
        controller.place(
            IslandLayout(
                display: Self.display(), prefersPill: false, metrics: controller.settings.values.metrics))
        controller.settingsChanged()
        #expect(controller.visibleSize.height < tall)
        controller.close()
        controller.settings.activityCount = 0
        #expect(controller.visibleSize == controller.layout.size(.compact))
    }

    @Test func swipesOpenFoldAndChangeTabs() throws {
        let controller = try controller([FakeDroplet(), FakeDroplet("tab", placement: .page)])
        controller.show()
        defer { controller.tearDown() }
        controller.swiped(.down)
        #expect(controller.machine.isOpen && controller.page == nil)
        controller.swiped(.left)
        #expect(controller.page == "tab")
        controller.swiped(.left)
        #expect(controller.page == "tab")
        controller.swiped(.right)
        #expect(controller.page == nil)
        controller.togglePin()
        controller.swiped(.up)
        #expect(controller.machine.isOpen)
        controller.togglePin()
        controller.swiped(.up)
        #expect(!controller.machine.isOpen)
    }

    /// The events go straight to the window's own view, not through the system.
    @Test func aTrackpadSwipeReachesTheIsland() throws {
        let controller = try controller()
        controller.show()
        defer { controller.tearDown() }
        func swipe(_ y: Int32) throws {
            let content = try #require(controller.panel.contentView)
            content.layoutSubtreeIfNeeded()
            let island = controller.panel.convertFromScreen(controller.layout.frame(for: controller.visibleSize))
            let view = try #require(content.hitTest(CGPoint(x: island.midX, y: island.midY)))
            for (phase, amount) in [(1, 0), (2, y / 2), (2, y / 2), (2, y / 2), (4, 0)] as [(Int64, Int32)] {
                let event = try #require(
                    CGEvent(
                        scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0
                    ))
                event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
                view.scrollWheel(with: try #require(NSEvent(cgEvent: event)))
            }
        }
        // These events carry no "natural" flag, so the wheel's direction is the opposite of the fingers'.
        try swipe(-40)
        #expect(controller.machine.isOpen)
        try swipe(40)
        #expect(!controller.machine.isOpen)
    }

    @Test func aDisplayChangeMovesTheOpenIsland() throws {
        let controller = try controller()
        controller.show()
        defer { controller.tearDown() }
        controller.open(page: nil)
        let number = controller.panel.windowNumber
        let layout = IslandLayout(display: Self.display(menuBarHeight: 32, x: 300), prefersPill: false)
        controller.place(layout)
        #expect(controller.machine.isOpen)
        #expect(controller.panel.windowNumber == number)
        #expect(controller.panel.frame == layout.windowFrame)
    }

    @Test func dragOpensInOneStepAndClosesAfterwards() async throws {
        let controller = try controller(timing: .init(collapse: .milliseconds(20)))
        controller.show()
        defer { controller.tearDown() }
        controller.edit()
        controller.close()
        controller.dragApproached()
        #expect(controller.machine.state == .dragging && !controller.isEditing)
        controller.dragEnded(dropped: true)
        #expect(controller.machine.isOpen)
        await wait { !controller.machine.isOpen }
    }

    /// A timer that ended while the island was open used to vanish without a trace.
    @Test func urgentNoticeShowsInsideTheOpenIsland() async throws {
        let controller = try controller()
        controller.show()
        defer { controller.tearDown() }
        controller.open(page: nil)
        let height = controller.visibleSize.height
        let urgent = notice(.urgent)
        notices.post(urgent)
        await wait { controller.urgentNotice == urgent }
        #expect(controller.visibleSize.height == height + IslandLayout.noticeHeight)
        #expect(controller.machine.isOpen)
        await wait { controller.urgentNotice == nil }
        #expect(controller.visibleSize.height == height)
    }

    @Test func otherNoticesWaitUntilItCloses() async throws {
        let controller = try controller()
        controller.show()
        defer { controller.tearDown() }
        controller.open(page: nil)
        let mail = notice(.normal)
        notices.post(mail)
        #expect(notices.current == nil)
        controller.close()
        #expect(notices.current == mail)
        await wait { controller.machine.phase == .notice }
        #expect(controller.notice == mail)
        await wait { controller.machine.phase == .compact }
    }

    @Test func noticesTakeTurnsByImportance() async {
        let (copy, newerCopy, mail, meeting) = (notice(.low), notice(.low), notice(.normal), notice(.urgent))
        notices.post(copy)
        notices.post(newerCopy)
        #expect(notices.current == newerCopy)
        notices.post(mail)
        #expect(notices.current == mail)
        notices.post(meeting)
        #expect(notices.current == meeting)
        // The mail was interrupted and gets another turn. The copies do not.
        await wait { notices.current == mail }
        await wait { notices.current == nil }
    }

    @Test func noticesWaitWhileTheDisplaySleepsAndExpire() {
        notices.isAwake = false
        let (old, new) = (notice(.urgent, expires: .now.addingTimeInterval(-1)), notice(.normal))
        notices.post(old)
        notices.post(new)
        #expect(notices.current == nil)
        notices.isAwake = true
        #expect(notices.current == new)
    }

    private func notice(of kind: NoticeKind, seconds: Double = 60) -> IslandNotice {
        IslandNotice(kind: kind, duration: .seconds(seconds)) { AnyView(Text("Notice")) }
    }

    /// Ten things at once must not be ten notices.
    @Test func manyOfOneKindBecomeOne() {
        for _ in 0..<10 { notices.post(notice(of: .mail)) }
        #expect(notices.current?.count == 1)
        notices.dismiss()
        #expect(notices.current?.count == 9)
        notices.dismiss()
        #expect(notices.current == nil)

        // Of a state only the newest one is true, and an answer to the user is never merged.
        let (plugged, unplugged) = (notice(of: .battery), notice(of: .battery))
        for next in [notice(of: .system), plugged, unplugged] { notices.post(next) }
        notices.dismiss()
        #expect(notices.current == unplugged)
        notices.stop()
    }

    @Test func meetingsAtOneTimeBecomeOneAndGoFirst() {
        notices.post(notice(of: .mail))
        for _ in 0..<3 { notices.post(notice(of: .meeting)) }
        #expect(notices.current?.kind == .meeting && notices.current?.count == 1)
        notices.dismiss()
        #expect(notices.current?.kind == .meeting && notices.current?.count == 2)
        notices.dismiss()
        #expect(notices.current?.kind == .mail)
        notices.stop()
    }

    @Test func aKindCanBeOffOrStayBesideTheNotch() async throws {
        let controller = try controller([])
        controller.show()
        defer { controller.tearDown() }
        notices.settings.values[style: .mail] = .off
        notices.post(notice(of: .mail))
        #expect(notices.current == nil)

        notices.settings.values[style: .meeting] = .brief
        notices.post(notice(of: .meeting))
        await wait { controller.activities.map(\.id) == ["notice"] }
        #expect(controller.machine.phase == .compact && controller.notice == nil)
        notices.dismiss()
        await wait { controller.activities.isEmpty }
    }

    @Test func soundsOnceAndOnlyForChosenKinds() {
        var played: [String] = []
        let center = NoticeCenter(settings: notices.settings) { played.append($0) }
        center.settings.sounds = [.mail]
        center.post(notice(of: .mail))
        #expect(played == ["Glass"])
        // The mail comes back after the meeting, without a second sound.
        center.post(notice(of: .meeting))
        center.dismiss()
        #expect(center.current?.kind == .mail && played.count == 1)
        center.stop()
    }

    @Test func quietHoursPassMidnight() throws {
        var values = NoticePreferences()
        let calendar = Calendar(identifier: .gregorian)
        func at(_ hour: Int, _ minute: Int = 0) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 4, hour: hour, minute: minute)))
        }
        #expect(try !values.isQuiet(.mail, at: at(23), calendar: calendar))
        values.hasQuietHours = true
        #expect(try values.isQuiet(.mail, at: at(23), calendar: calendar))
        #expect(try values.isQuiet(.mail, at: at(6, 59), calendar: calendar))
        #expect(try !values.isQuiet(.mail, at: at(7), calendar: calendar))
        #expect(try !values.isQuiet(.timer, at: at(23), calendar: calendar))
        values.allowsUrgent = false
        #expect(try values.isQuiet(.timer, at: at(23), calendar: calendar))
        (values.quietStart, values.quietEnd) = (9 * 60, 17 * 60)
        #expect(try values.isQuiet(.mail, at: at(12), calendar: calendar))
        #expect(try !values.isQuiet(.mail, at: at(23), calendar: calendar))
    }

    @Test func oldSwitchesMoveToTheNewSettings() throws {
        let defaults = try #require(UserDefaults(suiteName: "Notices.\(UUID().uuidString)"))
        defaults.set(false, forKey: "mailNotices")
        defaults.set(true, forKey: "mediaAnnounces")
        let settings = NoticeSettings.migrated(in: defaults)
        #expect(settings.values[style: .mail] == .off && settings.values[style: .song] == .full)
        settings.values[style: .mail] = .brief
        #expect(NoticeSettings.migrated(in: defaults).values[style: .mail] == .brief)
    }

    /// The window is much larger than the island. Its empty part must not take clicks from the menu bar.
    /// The clearest glass must still take them.
    @Test func onlyTheVisibleIslandTakesClicks() async throws {
        let screen = try #require(NSScreen.screens.first)
        let defaults = try #require(UserDefaults(suiteName: "IslandControllerTests.\(UUID().uuidString)"))
        let appearance = AppearanceSettings(defaults: defaults)
        appearance.values.theme = .custom
        appearance.values.customBase = .light
        appearance.values.islandBackdrop = .clear
        appearance.values.islandDensity = 0
        appearance.values.keepsIslandDark = false
        let display = Display(
            id: 9, key: "test", name: "Test", frame: screen.frame, menuBarHeight: 24, notch: nil)
        let layout = IslandLayout(display: display, prefersPill: false)
        let controller = IslandController(
            layout: layout, registry: DropletRegistry([FakeDroplet()], defaults: defaults),
            settings: IslandSettings(defaults: defaults), appearance: appearance, notices: notices, openSettings: {},
            drop: { _ in true })
        controller.show()
        defer { controller.tearDown() }
        func isHit(_ point: CGPoint) -> Bool {
            NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == controller.panel.windowNumber
        }
        let closed = layout.frame(for: controller.visibleSize)
        let below = CGPoint(x: closed.midX, y: closed.minY - 120)
        await wait { isHit(CGPoint(x: closed.midX, y: closed.midY)) }
        #expect(!isHit(CGPoint(x: closed.minX - 30, y: closed.midY)))
        #expect(!isHit(below))
        controller.open(page: nil)
        await wait { isHit(below) }
        // Between the edge and the first card there is only glass.
        let open = layout.frame(for: controller.visibleSize)
        await wait { isHit(CGPoint(x: open.minX + 6, y: open.midY)) }
        controller.close()
        await wait { !isHit(below) }
    }
}
