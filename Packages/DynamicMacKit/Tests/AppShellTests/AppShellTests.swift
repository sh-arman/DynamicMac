import AppKit
import Carbon.HIToolbox
import ClipboardKit
import CoreKit
import DesignSystem
import DropletKit
@preconcurrency import EventKit
import IslandKit
import Observation
import PersistenceKit
import PlatformKit
import SwiftUI
import Testing

@testable import AppShell
@testable import BuiltInDroplets
@testable import CaptureKit
@testable import CleanKit
@testable import PlatformKit

private nonisolated final class FakeLoginItem: LoginItem {
    struct Refused: Error {}

    let status: LoginItemStatus
    let refuses: Bool

    init(status: LoginItemStatus, refuses: Bool = false) {
        self.status = status
        self.refuses = refuses
    }

    func setEnabled(_ isEnabled: Bool) throws {
        if refuses { throw Refused() }
    }

    func openSystemSettings() {}
}

struct AppShellTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    private func makeContainer() -> AppContainer {
        AppContainer(
            dataDirectory: directory, defaults: defaults, pasteboard: .withUniqueName(),
            loginItem: FakeLoginItem(status: .disabled))
    }

    @Test func startsWithAWorkingDatabase() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = makeContainer()
        #expect(container.problem == nil)
        #expect(container.storage != nil)
        // Nothing is saved until the user agrees.
        #expect(container.storage?.clipboard.settings.isEnabled == false)
        #expect(!container.onboarding.isFinished)
    }

    @Test func dockMenuItemsKeepTheirTargets() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let menu = makeContainer().makeDockMenu()
        #expect(menu.items.count == 5)
        #expect(menu.items.allSatisfy { ($0.target as? NSObject)?.responds(to: $0.action) == true })
    }

    @Test func reportsAnUnusableDataFolderInsteadOfCrashing() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data().write(to: directory)
        let container = makeContainer()
        #expect(container.problem != nil)
        #expect(container.storage == nil)
        #expect(!container.droplets.widgets.isEmpty)
    }

    @Test func temporaryDataNeverUsesTheRealFolder() {
        let container = AppContainer.live(arguments: [AppContainer.temporaryDataArgument])
        defer {
            try? FileManager.default.removeItem(at: container.dataDirectory)
            // It has the name of the folder.
            container.defaults.removePersistentDomain(forName: container.dataDirectory.lastPathComponent)
        }
        #expect(container.dataDirectory.path().hasPrefix(URL.temporaryDirectory.path()))
    }

    @Test func refusedLoginItemChangeKeepsTheRealStatus() {
        let model = LoginItemModel(service: FakeLoginItem(status: .disabled, refuses: true))
        model.setEnabled(true)
        #expect(model.didFail)
        #expect(model.status == .disabled)
    }

    @Test func showsWhenMacOSStillNeedsApproval() {
        let model = LoginItemModel(service: FakeLoginItem(status: .needsApproval))
        model.setEnabled(true)
        #expect(!model.didFail)
        #expect(model.status == .needsApproval)
    }

    @Test func dropletsRememberTheirSettingAndDoNoWorkWhenOff() {
        final class Fake: Droplet {
            let info = DropletInfo(id: "fake", name: "Fake", symbol: "star", summary: "", placement: .widget)
            var isRunning = false
            func start() { isRunning = true }
            func stop() { isRunning = false }
            func makeView() -> AnyView { AnyView(EmptyView()) }
        }
        let fake = Fake()
        let registry = DropletRegistry([fake], defaults: defaults)
        #expect(!fake.isRunning)
        registry.start()
        #expect(fake.isRunning)
        registry.setEnabled(false, "fake")
        #expect(!fake.isRunning)
        #expect(registry.widgets.isEmpty)
        #expect(DropletRegistry([Fake()], defaults: defaults).enabledIDs.isEmpty)
    }

    @Test func timerCountsPausesAndFinishes() async throws {
        var didFinish = false
        let timer = TimerDroplet(defaults: defaults) { _ in didFinish = true }
        timer.begin(0.3)
        #expect(timer.status != nil)
        timer.toggle()
        try await Task.sleep(for: .milliseconds(500))
        #expect(!didFinish)
        timer.toggle()
        for _ in 0..<50 where !didFinish { try await Task.sleep(for: .milliseconds(100)) }
        #expect(didFinish)
        #expect(timer.status == nil)
        #expect(TimerDroplet.format(65) == "1:05")
        #expect(TimerDroplet.format(3661) == "1:01:01")
    }

    @Test func batteryAnnouncesOnlyChangesThatMatter() {
        var notices: [String] = []
        let droplet = BatteryDroplet(defaults: defaults) { title, _, _ in notices.append(title) }
        droplet.update(BatteryState(percent: 22, isCharging: false, isPluggedIn: false))
        droplet.update(BatteryState(percent: 21, isCharging: false, isPluggedIn: false))
        #expect(notices.isEmpty)
        droplet.update(BatteryState(percent: 20, isCharging: false, isPluggedIn: false))
        droplet.update(BatteryState(percent: 20, isCharging: true, isPluggedIn: true))
        #expect(notices == ["Battery low, 20%", "Charging, 20%"])
        droplet.settings.warnsWhenLow = false
        droplet.settings.announcesPower = false
        droplet.update(BatteryState(percent: 11, isCharging: false, isPluggedIn: false))
        droplet.update(BatteryState(percent: 10, isCharging: false, isPluggedIn: false))
        #expect(notices.count == 2)
    }

    @Test func theBatteryTellsItsStatesApart() {
        func state(_ percent: Int, _ isCharging: Bool, _ isPluggedIn: Bool, _ isCharged: Bool = false) -> BatteryState {
            BatteryState(
                percent: percent, isCharging: isCharging, isPluggedIn: isPluggedIn, minutesLeft: 65,
                isCharged: isCharged)
        }
        #expect(state(50, true, true).power == .charging && state(50, true, true).detail == "1h 5m until full")
        #expect(state(80, false, true).power == .pluggedIn && state(80, false, true).detail == "Plugged in")
        #expect(state(98, false, true, true).power == .full && state(100, false, true).power == .full)
        #expect(state(50, false, false).power == .onBattery && state(50, false, false).detail == "1h 5m left")
        #expect(state(100, false, false).power == .onBattery)
        #expect(state(15, false, false).tint == .red && state(15, true, true).tint == .green)
    }

    @Test func theBatteryIsReadOnceForAll() {
        var reads = 0
        let monitor = BatteryMonitor {
            reads += 1
            return BatteryState(percent: 50, isCharging: false, isPluggedIn: false)
        }
        let droplet = BatteryDroplet(defaults: defaults, monitor: monitor) { _, _, _ in }
        monitor.start()
        droplet.start()
        droplet.start()
        #expect(reads == 1 && droplet.battery?.percent == 50)
        droplet.stop()
        droplet.update(BatteryState(percent: 49, isCharging: false, isPluggedIn: false))
        #expect(monitor.battery?.percent == 49)
        monitor.stop()
        monitor.start()
        #expect(reads == 2 && monitor.battery?.percent == 50)
        monitor.stop()
    }

    @Test func systemReadsRealNumbers() async throws {
        let droplet = SystemDroplet(defaults: defaults)
        droplet.sample()
        #expect(droplet.history.isEmpty)
        let memory = try #require(droplet.memory)
        #expect(memory.total == ProcessInfo.processInfo.physicalMemory)
        #expect((0.05...1).contains(memory.share))
        try await Task.sleep(for: .milliseconds(300))
        droplet.sample()
        #expect((0...1).contains(try #require(droplet.current?.processor)))
        #expect(SystemReadings.network() != nil)
        let space = try #require(await SystemReadings.space())
        #expect(space.available > 0 && space.available <= space.total)
        droplet.stop()
        #expect(droplet.history.isEmpty && droplet.memory == nil)
        // The counter has started over.
        let share = SystemReadings.Ticks(busy: 4, idle: 5).share(since: .init(busy: .max, idle: 0))
        #expect(share == 0.5)
    }

    @Test func aClosedWindowDropsItsContent() async throws {
        let presenter = WindowPresenter {}
        let window = presenter.prepare { Text("Content") }
        #expect(window.contentView is NSHostingView<AnyView>)
        window.close()
        try await Task.sleep(for: .milliseconds(200))
        #expect(!(window.contentView is NSHostingView<AnyView>))
        #expect(presenter.prepare { Text("Again") } === window)
        #expect(window.contentView is NSHostingView<AnyView>)
    }

    @Test func settingsOpenWhereTheyWereLeft() {
        let navigation = Navigation()
        #expect(navigation.route == .place(.dashboard) && navigation.settingsPage == .general)
        navigation.route = .settings(.mail)
        navigation.route = .place(.notes)
        #expect(navigation.settingsPage == .mail)
        // Every feature with options leads to a page of its own.
        let pages = MainView.Place.allCases.compactMap(\.settings)
        #expect(Set(pages).count == pages.count && pages.count == MainView.Place.allCases.count - 1)
    }

    @Test func commandSearchClosesBeforeItRuns() {
        let palette = PaletteModel { _ in [] }
        var wasOpen: Bool?
        palette.open([
            Command(id: "a", title: "Sample", detail: "", symbol: "star") { wasOpen = palette.isOpen }
        ])
        #expect(palette.isOpen)
        palette.query = "sam"
        palette.run()
        #expect(wasOpen == false)
    }

    @Test func everyPlayerSaysWhatItCanDo() {
        func state(
            access: Automation.Access?, isInstalled: Bool = true, isUsed: Bool = true, isBrowser: Bool = true,
            canControl: Bool? = nil
        ) -> MediaState {
            MediaState(
                isAvailable: true, isInstalled: isInstalled, isUsed: isUsed, access: access, isBrowser: isBrowser,
                canControl: canControl)
        }
        #expect(state(access: .granted, isInstalled: false) == .missing)
        #expect(state(access: .granted, isUsed: false) == .off)
        #expect(state(access: nil) == .closed && state(access: .notRunning) == .closed)
        #expect(state(access: .granted, isBrowser: false) == .connected)
        // A browser that may only be asked for titles is not connected.
        #expect(state(access: .granted) == .waiting && state(access: .granted, canControl: false) == .titlesOnly)
        #expect(state(access: .granted, canControl: true) == .connected)
        #expect(state(access: .undecided) == .undecided && state(access: .denied) == .denied)
        #expect(MediaSource.volume(.nan) == nil && MediaSource.volume(3) == 1 && MediaSource.volume(nil) == nil)
    }

    @Test func lowPowerModeReachesEverything() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = makeContainer()
        container.general.followsLowPowerMode = false
        container.applyPower()
        let (system, clipboard) = (container.tools.system, container.storage?.clipboard)
        #expect(system.interval == 3 && clipboard?.pace == .full)
        container.general.savesPower = true
        container.applyPower()
        #expect(system.interval == 6 && clipboard?.pace == .saving)
        #expect(container.integrations.mail.interval == 600)
        #expect(container.appearance.look.motion == .subtle && container.appearance.look.window.backdrop == .solid)
        // It changes how things look, but not what the user chose.
        #expect(AppearanceSettings(defaults: defaults).values == AppearancePreferences())
        #expect(container.appearance.backdrop == .frosted)
    }

    @Test func batteryAndAnEmptyRoomSlowThingsDown() {
        #expect(Pace(isSaving: false, isOnBattery: false, isUnattended: false) == .full)
        #expect(Pace(isSaving: false, isOnBattery: true, isUnattended: false) == .easy)
        #expect(Pace(isSaving: false, isOnBattery: false, isUnattended: true) == .easy)
        #expect(Pace(isSaving: true, isOnBattery: true, isUnattended: true) == .saving)
        let (mail, system) = (
            MailDroplet(defaults: defaults, online: OnlineAccounts(defaults: defaults)) { _ in },
            SystemDroplet(defaults: defaults)
        )
        #expect(mail.interval == 120 && system.interval == 3)
        mail.setPace(.easy)
        system.setPace(.easy)
        #expect(mail.interval == 300 && system.interval == 5)
        // A longer time that the user chose stays.
        mail.settings.minutes = 15
        mail.setPace(.saving)
        #expect(mail.interval == 900)
    }

    @Test func watchersShareTheLooks() {
        let now = Date.now
        #expect(MusicDroplet.isDue(nil, after: 2, now: now))
        #expect(!MusicDroplet.isDue(now - 1, after: 2, now: now))
        #expect(MusicDroplet.isDue(now - 1.9, after: 2, now: now))
    }

    @Test func theBusiestAppsAlwaysNameThisOne() {
        func use(_ id: pid_t) -> SystemReadings.AppUse {
            SystemReadings.AppUse(id: id, name: "Sample", bundleID: nil, processor: 0, memory: 0)
        }
        let own = ProcessInfo.processInfo.processIdentifier
        let others = (1...6).map { use(own + $0) }
        #expect(SystemDashboard.listed(others + [use(own)]).map(\.id) == others.prefix(5).map(\.id) + [own])
        #expect(SystemDashboard.listed([use(own)] + others).count == 5)
        #expect(SystemDashboard.name("", URL(filePath: "/Sample/Helper.app")) == "Helper")
        #expect(SystemDashboard.name("Sample", nil) == "Sample" && SystemDashboard.name(" ", nil) == "Unknown")
        #expect(SystemDashboard.text(for: 90.4) == "90 seconds" && SystemDashboard.text(for: 600) == "10 minutes")
    }

    @Test func speedsNeedACounterThatGrows() {
        let old = SystemReadings.Traffic(incoming: 1000, outgoing: 500)
        let new = SystemReadings.Traffic(incoming: 5000, outgoing: 500)
        #expect(new.rate(since: old, seconds: 2) == SystemReadings.Rate(incoming: 2000, outgoing: 0))
        #expect(old.rate(since: new, seconds: 2) == nil)
        #expect(new.rate(since: old, seconds: 0) == nil)
        // A network counter starts over at 4 GB.
        let before = SystemReadings.Interfaces(counters: [1: .init(incoming: .max - 99, outgoing: 0)])
        let after = SystemReadings.Interfaces(
            counters: [1: .init(incoming: 100, outgoing: 50), 2: .init(incoming: 9999, outgoing: 0)])
        #expect(after.rate(since: before, seconds: 2) == SystemReadings.Rate(incoming: 100, outgoing: 25))
        #expect(after.rate(since: before, seconds: 90) == nil)
        #expect(SystemPreferences.Value.scaled([0, 50_000]) == [0, 0.5])
        #expect(SystemPreferences.Value.scaled([200_000, 100_000]) == [1, 0.5])
        #expect(SystemDroplet.speed(.nan) == "0 KB/s")
        #expect(SystemDroplet.speed(.infinity) == "0 KB/s")
    }

    @Test func warnsOnceUntilThingsAreFineAgain() {
        var notices = 0
        let droplet = SystemDroplet(defaults: defaults) { _, _, _ in notices += 1 }
        droplet.settings.warnsAboutProcessor = true
        let minute = 60 / droplet.interval
        for _ in 1..<minute { droplet.add(.init(processor: 0.95)) }
        #expect(notices == 0)
        for _ in 0..<minute { droplet.add(.init(processor: 0.95)) }
        #expect(notices == 1)
        droplet.add(.init(processor: 0.8))
        for _ in 0..<minute { droplet.add(.init(processor: 0.95)) }
        #expect(notices == 1)
        droplet.add(.init(processor: 0.2))
        for _ in 0..<minute { droplet.add(.init(processor: 0.95)) }
        #expect(notices == 2)
        for _ in 0..<SystemDroplet.capacity { droplet.add(.init()) }
        #expect(droplet.history.count == SystemDroplet.capacity)
    }

    @Test func theSystemIsReadOnlyForSomeone() async {
        let droplet = SystemDroplet(defaults: defaults)
        #expect(!droplet.isNeeded)
        droplet.start()
        try? await Task.sleep(for: .milliseconds(700))
        #expect(droplet.history.isEmpty)
        let watcher = Task { await droplet.watch(everything: true) }
        for _ in 0..<50 where droplet.current == nil { try? await Task.sleep(for: .milliseconds(100)) }
        #expect(droplet.isNeeded && droplet.current != nil)
        watcher.cancel()
        await watcher.value
        #expect(!droplet.isNeeded)
        droplet.settings.warnsAboutProcessor = true
        #expect(droplet.isNeeded)
        droplet.stop()
    }

    @Test func newsEndsAPause() async {
        let waker = Waker()
        let start = ContinuousClock.now
        let sleeper = Task { await waker.sleep(for: .seconds(60), tolerance: .zero) }
        try? await Task.sleep(for: .milliseconds(50))
        waker.wake()
        await sleeper.value
        // It also counts when it comes between two pauses.
        waker.wake()
        await waker.sleep(for: .seconds(60), tolerance: .zero)
        let cancelled = Task { await waker.sleep(for: .seconds(60), tolerance: .zero) }
        cancelled.cancel()
        await cancelled.value
        #expect(start.duration(to: .now) < .seconds(10))
    }

    @Test func aPageThatStillLoadsIsAskedAgainSoon() {
        #expect((1...5).map { MusicDroplet.pause(afterMisses: $0, atMost: 8) } == [1, 2, 4, 8, 8])
        #expect((1...5).map { ScriptRunner.rest(after: $0) } == [3, 12, 48, 60, 60])
    }

    @Test func soundCanBeWatchedMoreThanOnce() {
        let watch = SoundWatch(prefixes: ["test.app.that.does.not.exist"]) {}
        let isPossible = watch.start()
        #expect(watch.start() == isPossible)
        watch.stop()
        #expect(watch.start() == isPossible)
        watch.stop()
    }

    @Test func onlyTheChosenValueIsBesideTheNotch() {
        let droplet = SystemDroplet(defaults: defaults)
        droplet.add(.init(processor: 0.42, memory: 0.5))
        #expect(droplet.status == nil)
        droplet.settings.besideNotch = .processor
        #expect(droplet.status?.text == "42%")
        droplet.settings.besideNotch = .network
        #expect(droplet.status == nil)
    }

    @Test func aFinishedSetupWithoutAnArrangementGetsTheNewOne() {
        defer { try? FileManager.default.removeItem(at: directory) }
        makeContainer().onboarding.finish()
        for key in ["disabledDroplets", "dropletOrder", "dropletColumns"] { defaults.removeObject(forKey: key) }
        defaults.set(true, forKey: "islandShowsInFullScreen")
        let container = makeContainer()
        #expect(container.island.currentPreset == .balanced)
        #expect(container.island.settings.showsInFullScreen)
    }

    @Test func stayAwakeTurnsItselfOff() async throws {
        let droplet = AwakeDroplet()
        droplet.turnOn(for: 0.2)
        #expect(droplet.until != nil)
        // A busy machine may wake the task late.
        for _ in 0..<50 where droplet.until != nil { try await Task.sleep(for: .milliseconds(100)) }
        #expect(droplet.until == nil)
    }

    @Test func shortcutsPersistAndNeverOverlap() {
        let model = ShortcutModel(defaults: defaults)
        let shortcut = Shortcut(keyCode: kVK_ANSI_K, modifiers: cmdKey | controlKey)
        #expect(shortcut.label == "⌃⌘K")
        model.set(shortcut, for: .history)
        model.set(shortcut, for: .pause)
        #expect(model.shortcuts[.history] == nil)
        let reloaded = ShortcutModel(defaults: defaults)
        #expect(reloaded.shortcuts[.pause] == shortcut)
        #expect(reloaded.shortcuts[.history] == nil)
        #expect(reloaded.shortcuts[.island] == AppCommand.island.defaultShortcut)
    }

    @Test func dropletsKeepTheirPlace() {
        final class Fake: Droplet {
            let info: DropletInfo
            init(_ id: String) {
                info = DropletInfo(id: id, name: id, symbol: "star", summary: "", placement: .widget)
            }
            func start() {}
            func stop() {}
            func makeView() -> AnyView { AnyView(EmptyView()) }
        }
        let registry = DropletRegistry(["a", "b", "c"].map(Fake.init), defaults: defaults)
        registry.move("a", beside: "c", after: true)
        #expect(registry.widgets.map(\.info.id) == ["b", "c", "a"])
        registry.setEnabled(false, "a")
        #expect(registry.unused.map(\.info.id) == ["a"])
        // Dragging one back in turns it on.
        registry.move("a", beside: "b", after: false)
        registry.setColumns(2, "a")
        let reloaded = DropletRegistry(["a", "b", "c", "new"].map(Fake.init), defaults: defaults)
        #expect(reloaded.widgets.map(\.info.id) == ["a", "b", "c", "new"])
        #expect(reloaded.columns == ["a": 2, "b": 1, "c": 1, "new": 1])
        reloaded.step("a", forward: true)
        reloaded.step("new", forward: true)
        #expect(reloaded.widgets.map(\.info.id) == ["b", "a", "c", "new"])
        // One that is in the island trades places, and a new one takes over the place and its size.
        reloaded.put("c", inPlaceOf: "a")
        #expect(reloaded.widgets.map(\.info.id) == ["b", "c", "a", "new"])
        #expect(reloaded.columns["c"] == 2 && reloaded.columns["a"] == 1)
        reloaded.setEnabled(false, "new")
        reloaded.put("new", inPlaceOf: "c")
        #expect(reloaded.widgets.map(\.info.id) == ["b", "new", "a"])
        #expect(reloaded.unused.map(\.info.id) == ["c"])
        #expect(reloaded.columns["new"] == 2)
        reloaded.setColumns(9, "a")
        #expect(reloaded.columns["a"] == 3)
        // Widths from before version 0.3.
        defaults.removeObject(forKey: "dropletColumns")
        defaults.set(["c"], forKey: "wideDroplets")
        #expect(DropletRegistry(["a", "c"].map(Fake.init), defaults: defaults).columns == ["a": 1, "c": 2])
    }

    @Test func joinsOnlyRealMeetingServices() throws {
        let zoom = try #require(URL(string: "https://us02web.zoom.us/j/123"))
        #expect(MeetingLink.find(in: nil, "Room 4", "Join: https://us02web.zoom.us/j/123 now") == zoom)
        #expect(MeetingLink.find(in: nil, "https://meet.google.com/abc-defg-hij")?.host() == "meet.google.com")
        for fake in ["https://zoom.us.example.com/j/1", "https://notzoom.us/j/1", "http://zoom.us/j/1"] {
            #expect(MeetingLink.find(in: URL(string: fake), fake) == nil)
        }
    }

    @Test func remindsOnceTheMeetingIsClose() {
        let settings = CalendarSettings(defaults: defaults)
        let now = Date.now
        func event(in minutes: Double, meeting: Bool) -> CalendarDroplet.Event {
            CalendarDroplet.Event(
                id: "1", title: "Sample", start: now.addingTimeInterval(minutes * 60),
                end: now.addingTimeInterval((minutes + 30) * 60), isAllDay: false, color: .red,
                meeting: meeting ? URL(string: "https://zoom.us/j/1") : nil)
        }
        #expect(CalendarDroplet.isDue(event(in: 4, meeting: true), now: now, settings: settings))
        #expect(!CalendarDroplet.isDue(event(in: 6, meeting: true), now: now, settings: settings))
        #expect(!CalendarDroplet.isDue(event(in: -1, meeting: true), now: now, settings: settings))
        #expect(!CalendarDroplet.isDue(event(in: 4, meeting: false), now: now, settings: settings))
        settings.reminderMinutes = 0
        #expect(!CalendarDroplet.isDue(event(in: 4, meeting: true), now: now, settings: settings))
    }

    @Test func announcesOnlyNewMail() {
        var notices = 0
        let mail = MailDroplet(defaults: defaults, online: OnlineAccounts(defaults: defaults)) { _ in notices += 1 }
        func message(_ id: String, account: String = "Work") -> MailDroplet.Message {
            MailDroplet.Message(
                id: id, subject: "Sample", sender: "\"Ada\" <a@example.com>", date: .now, account: account)
        }
        mail.settings.usesMailApp = true
        mail.update(total: 1, found: [message("1")])
        #expect(notices == 0)
        mail.update(total: 2, found: [message("1"), message("2")])
        #expect(notices == 1)
        #expect(mail.unread == 2)
        mail.settings.hiddenAccounts = ["Work"]
        mail.update(total: 3, found: [message("1"), message("2"), message("3")])
        #expect(notices == 1)
        #expect(mail.unread == 0)
        #expect(message("a/b?c@d").url?.absoluteString == "message://%3Ca%2Fb%3Fc%40d%3E")
        #expect(message("1").name == "Ada")
    }

    @Test func aMutedAccountIsNotAnnounced() {
        var notices = 0
        let mail = MailDroplet(defaults: defaults, online: OnlineAccounts(defaults: defaults)) { _ in notices += 1 }
        mail.settings.mutedAccounts = ["Work"]
        mail.update(total: 0, found: [])
        for (id, account) in [("1", "Work"), ("2", "Home")] {
            mail.update(
                total: 1,
                found: [MailDroplet.Message(id: id, subject: "Sample", sender: "Ada", date: .now, account: account)])
        }
        #expect(notices == 1)
    }

    @Test func focusAndBreaksTakeTurns() {
        var messages: [String] = []
        let timer = TimerDroplet(defaults: defaults) { messages.append($0) }
        (timer.settings.rounds, timer.settings.playsSound) = (2, false)
        timer.beginFocus()
        #expect(timer.remaining > 24 * 60)
        timer.finish()
        #expect(timer.session?.isBreak == true && timer.total == 300 && timer.state.isRunning)
        timer.settings.startsNext = false
        timer.finish()
        #expect(timer.session == TimerDroplet.Session(round: 2) && timer.state == .paused(remaining: 1500))
        timer.finish()
        #expect(timer.total == 900)
        timer.finish()
        #expect(!timer.isActive && timer.session == nil)
        #expect(messages == ["Time for a break", "Time to focus", "Time for a break", "All 2 rounds are done"])
        timer.begin(minutes: 5)
        #expect(timer.session == nil)
        timer.cancel()
    }

    /// Draws views off screen, with sample data only. Set `DYNAMICMAC_PICTURES` to a folder to look at them.
    @Test func newPagesAndCardsDraw() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = makeContainer()
        container.notices.hasQuietHours = true
        let (timer, downloads) = (container.tools.timer, container.tools.downloads)
        timer.beginFocus()
        defer { timer.cancel() }
        downloads.add(["Sample report.pdf", "Holiday pictures.zip"].map { URL(filePath: "/tmp/\($0)") })
        container.navigation.route = .place(.cleaner)
        // The other pages would ask players, mail or calendars of this Mac.
        for page in [
            SettingsView.Page.notices, .downloads, .tools, .system, .capture, .clipboard, .island, .cleaner,
            .performance,
        ] {
            container.navigation.route = .settings(page)
            let view = AnyView(SettingsView(container: container))
            try await draw(page.rawValue, CGSize(width: 880, height: 1300), view, container)
        }
        // The features have not been started, so none of these asks another app either.
        for place in MainView.Place.allCases where place != .cleaner {
            container.navigation.route = .place(place)
            let view = AnyView(MainView(container: container))
            try await draw("Window \(place.rawValue)", CGSize(width: 1080, height: 700), view, container)
        }
        let online = OnlineAccounts(defaults: defaults, vault: TestVault()) { _ in (Data(), 200) }
        let mail = MailDroplet(defaults: defaults, online: online) { _ in }
        try await online.add(Self.tokens(), from: .gmail)
        let account = OnlineAccount(provider: .gmail, address: "a@example.com")
        mail.update(
            account.id, total: 1,
            found: (0..<4).map {
                MailDroplet.Message(
                    id: "\($0)", subject: "Sample subject \($0)", sender: "Ada <a@example.com>",
                    date: .now.addingTimeInterval(-4000 * Double($0)), account: account.address, page: account.page,
                    isUnread: $0 == 0, isImportant: $0 == 1)
            })
        mail.previews = [
            "0": "The first words of a message, long enough to be cut off at the end of the line.", "2": "Hi",
        ]
        for width in [472, 227] as [CGFloat] {
            let card = mail.makeView().padding(Spacing.card).cardSurface(radius: Radius.widget)
                .background(.black).colorScheme(.dark)
            try await draw("Mail card \(Int(width))", CGSize(width: width, height: 170), AnyView(card), container)
        }
        let inbox = AnyView(MailBoard(droplet: mail).padding().background(.background))
        try await draw("Mail connected", CGSize(width: 860, height: 600), inbox, container)
        let calendar = CalendarDroplet(defaults: defaults, online: online) { _ in }
        let editor = AnyView(EventEditor(droplet: calendar, draft: EventDraft(from: .now)).background(.background))
        try await draw("Event editor", CGSize(width: 460, height: 560), editor, container)
        container.navigation.route = .place(.cleaner)
        container.navigation.showsOptions = true
        for (name, view) in [("Timer card", timer.makeView()), ("Downloads card", downloads.makeView())] {
            let card = AnyView(view.padding().background(.black).colorScheme(.dark))
            try await draw(name, CGSize(width: 230, height: 130), card, container)
        }
        try await draw(
            "Window Cleaner with options", CGSize(width: 1080, height: 700), AnyView(MainView(container: container)),
            container)
        let home = directory.appending(path: "home").resolvingSymlinksInPath()
        let logs = home.appending(path: "Library/Logs")
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        for name in ["Sample.log", "A sample with a rather long name that needs room.log"] {
            let file = logs.appending(path: name)
            try Data(count: 300_000).write(to: file)
            try FileManager.default.setAttributes(
                [.modificationDate: Date.now.addingTimeInterval(-2_000_000)],
                ofItemAtPath: file.path(percentEncoded: false))
        }
        let cleaner = Cleaner(defaults: defaults, home: home, trash: { _ in })
        #expect(cleaner.allow(logs, for: .logs) == nil)
        cleaner.scan()
        for _ in 0..<200 where cleaner.isBusy { try await Task.sleep(for: .milliseconds(10)) }
        let list = AnyView(CleanView(cleaner: cleaner).padding().background(.black).colorScheme(.dark))
        try await draw("Cleaner list", CGSize(width: 680, height: 480), list, container)
        let quick = SystemTool(
            name: "Clean", detail: "Caches", button: QuickCleanButton(cleaner: cleaner),
            panel: QuickCleanPanel(cleaner: cleaner, allow: {}, showFiles: {}),
            close: QuickCleanClose(cleaner: cleaner), isActive: { cleaner.isQuick })
        let states: [(name: String, battery: BatteryState?)] = [
            ("on battery", BatteryState(percent: 64, isCharging: false, isPluggedIn: false, minutesLeft: 312)),
            ("low", BatteryState(percent: 9, isCharging: false, isPluggedIn: false)),
            ("charging", BatteryState(percent: 85, isCharging: true, isPluggedIn: true, minutesLeft: 41)),
            ("plugged in", BatteryState(percent: 80, isCharging: false, isPluggedIn: true)),
            ("full", BatteryState(percent: 100, isCharging: false, isPluggedIn: true, isCharged: true)),
            ("no battery", nil),
        ]
        func drawSystem(_ name: String, _ width: CGFloat, _ system: SystemDroplet, isDark: Bool = true) async throws {
            let card = system.makeView().padding(Spacing.card).cardSurface(radius: Radius.widget)
                .background(isDark ? .black : .white).colorScheme(isDark ? .dark : .light)
            try await draw(
                "System \(Int(width)) \(name)", CGSize(width: width, height: width > 300 ? 98 : 134), AnyView(card),
                container)
        }
        func fill(_ system: SystemDroplet) {
            system.sample()
            for step in 0..<30 {
                let share = 0.3 + 0.2 * sin(Double(step) / 3)
                system.add(.init(processor: share, memory: 0.7, network: .init(incoming: share * 2e6, outgoing: 4000)))
            }
        }
        for (name, battery) in states {
            let system = SystemDroplet(defaults: defaults, power: BatteryMonitor { battery }, tool: quick)
            fill(system)
            for width in [472, 227] as [CGFloat] { try await drawSystem(name, width, system) }
        }
        let system = SystemDroplet(defaults: defaults, power: BatteryMonitor { states[2].battery }, tool: quick)
        fill(system)
        for width in [472, 340, 227, 169] as [CGFloat] {
            try await drawSystem("light", width, system, isDark: false)
            try await drawSystem("dark", width, system)
        }
        system.settings.graph = .network
        try await drawSystem("network", 472, system)
        cleaner.beginQuick()
        for width in [472, 227, 169] as [CGFloat] { try await drawSystem("looking", width, system) }
        for _ in 0..<300 where cleaner.isBusy { try await Task.sleep(for: .milliseconds(10)) }
        for width in [472, 227, 169] as [CGFloat] { try await drawSystem("cleaned", width, system) }
        #expect(cleaner.phase == .finished)
        cleaner.endQuick()
        let music = container.integrations.music
        let picture = NSImage(size: NSSize(width: 320, height: 180), flipped: false) { rect in
            NSColor.systemTeal.setFill()
            rect.fill()
            return true
        }
        var track = MediaSource.Track(
            title: "A sample video with a title that is too long for the card", artist: "Sample channel",
            duration: 1729, position: 1665, isPlaying: true, volume: 0.6)
        for (name, isControllable) in [("Player", true), ("Player without controls", false)] {
            track.isControllable = isControllable
            let player = Player(
                track: track, source: .chrome, artwork: picture, checkedAt: .now, send: { _ in }, show: {},
                allowControls: {})
            let card = AnyView(player.padding().background(.black).colorScheme(.dark))
            try await draw(name, CGSize(width: 300, height: 190), card, container)
        }
        for browser in [MediaSource.chrome, .safari] {
            let guide = ControlsGuide(browser: browser, droplet: music).padding().frame(width: 420, height: 90)
            let note = AnyView(guide.background(.black).colorScheme(.dark))
            try await draw("Guide \(browser.name)", CGSize(width: 420, height: 90), note, container)
        }
    }

    /// Takes a minute, so it runs only with `DYNAMICMAC_MEASURE` set. Without the features that ask other apps.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DYNAMICMAC_MEASURE"] != nil))
    func openingAndClosingKeepsTheMemorySteady() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = makeContainer()
        for id in ["music", "mail", "calendar"] { container.droplets.setEnabled(false, id) }
        container.droplets.start()
        container.island.start()
        defer {
            container.island.stop()
            container.droplets.stop()
        }
        var readings: [Int] = []
        for round in 0..<120 {
            container.island.open(page: round % 3 == 0 ? "clipboard" : "home")
            try await Task.sleep(for: .milliseconds(250))
            container.island.close()
            try await Task.sleep(for: .milliseconds(250))
            if round % 20 == 19 { readings.append(Self.footprint()) }
        }
        print("Memory in MB after each 20 rounds: \(readings)")
        #expect(readings[5] - readings[1] < 15)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DYNAMICMAC_MEASURE"] != nil))
    func readingTextInPicturesKeepsTheMemorySteady() async throws {
        var readings = [Self.footprint()]
        for round in 1...50 {
            // The picture itself must not be what fills the memory.
            let data = autoreleasepool {
                let image = NSImage(size: NSSize(width: 1400, height: 900), flipped: false) { rect in
                    NSColor.white.setFill()
                    rect.fill()
                    for line in 0..<20 {
                        ("Sample line \(line) of picture \(round)" as NSString).draw(
                            at: NSPoint(x: 60, y: 40 + line * 42),
                            withAttributes: [.font: NSFont.systemFont(ofSize: 28)])
                    }
                    return true
                }
                return image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?
                    .representation(using: .png, properties: [:])
            }
            let text = try await TextRecognizer.text(in: try #require(data), language: nil)
            #expect(text.contains("Sample line"))
            // Making pictures without a pause fills the memory by itself.
            try await Task.sleep(for: .milliseconds(400))
            if round % 10 == 0 { readings.append(Self.footprint()) }
        }
        try await Task.sleep(for: .seconds(20))
        readings.append(Self.footprint())
        print("Memory in MB before, after each 10 pictures, and 20 s later: \(readings)")
        #expect((readings.max() ?? 0) < 500 && (readings.last ?? 0) < 300)
    }

    private static func footprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return Int(info.phys_footprint / 1_048_576)
    }

    private func draw(_ name: String, _ size: CGSize, _ view: AnyView, _ container: AppContainer) async throws {
        let host = NSHostingView(rootView: view.background(.background).styled(by: container.appearance))
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil }
        try await Task.sleep(for: .milliseconds(200))
        host.layoutSubtreeIfNeeded()
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        guard let folder = ProcessInfo.processInfo.environment["DYNAMICMAC_PICTURES"] else { return }
        try image.representation(using: .png, properties: [:])?.write(
            to: URL(filePath: folder).appending(path: "\(name).png"))
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<250 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(condition())
    }

    /// With a folder of its own, never the real one.
    @Test func followsDownloadsFromStartToEnd() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("old".utf8).write(to: folder.appending(path: "old.txt"))
        var notices: [IslandNotice] = []
        let downloads = DownloadsDroplet(defaults: defaults) { notices.append($0) }
        downloads.settings.folder = try FileBookmark.create(for: folder)
        downloads.start()
        defer { downloads.stop() }
        #expect(!downloads.hasContent)

        let partial = folder.appending(path: "sample.zip.crdownload")
        try Data("half".utf8).write(to: partial)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = partial.resolvingSymlinksInPath()
        progress.publish()
        progress.completedUnitCount = 40
        await waitUntil { downloads.running.first?.fraction == 0.4 }
        #expect(downloads.running.first?.name == "sample.zip")
        #expect(downloads.status?.text.contains("40") == true)
        #expect(notices.isEmpty)

        progress.unpublish()
        try FileManager.default.moveItem(at: partial, to: folder.appending(path: "sample.zip"))
        await waitUntil { downloads.arrived.map(\.lastPathComponent) == ["sample.zip"] }
        await waitUntil { downloads.running.isEmpty }
        #expect(notices.map(\.kind) == [.download] && downloads.status == nil)
    }

    /// Keys in memory, so that a test never touches the Keychain.
    private actor TestVault: TokenVault {
        private(set) var keys: [String: String] = [:]
        private(set) var reads = 0
        /// Keys of an earlier build, which macOS lets nobody else change.
        private var locked: Set<String> = []
        func lock() { locked = Set(keys.keys) }
        func put(_ key: String, as name: String) { keys[name] = key }
        func names() -> [String] { Array(keys.keys) }
        func read(_ name: String) -> String? {
            reads += 1
            return keys[name]
        }
        func save(_ key: String, as name: String) -> Bool {
            guard !locked.contains(name) else { return false }
            keys[name] = key
            return true
        }
        func remove(_ name: String) -> Bool {
            guard !locked.contains(name) else { return false }
            keys[name] = nil
            return true
        }

        private(set) var renewals = 0
        func count() { renewals += 1 }
    }

    private static let identity = Data(#"{"email":"a@example.com"}"#.utf8).base64URL

    private static func tokens(expires: Int = 3600) throws -> OnlineTokens {
        try JSONDecoder().decode(
            OnlineTokens.self,
            from: Data(
                #"{"access_token":"a","refresh_token":"r1","expires_in":\#(expires),"id_token":"x.\#(identity).y"}"#
                    .utf8))
    }

    /// macOS would ask for the password of the Keychain when another build reads the key.
    @Test func anUpdateReadsTheOldKeyOnlyWhenAsked() async throws {
        let vault = TestVault()
        let answer: OnlineClient.Load = { _ in
            (Data(#"{"access_token":"b","refresh_token":"r2","expires_in":3600}"#.utf8), 200)
        }
        let account = OnlineAccount(provider: .gmail, address: "a@example.com")
        let old = OnlineAccounts(defaults: defaults, vault: vault, owner: "old", load: answer)
        try await old.add(Self.tokens(), from: .gmail)
        await vault.lock()
        let new = OnlineAccounts(defaults: defaults, vault: vault, owner: "new", load: answer)
        await #expect(throws: OnlineError.updated) { try await new.ask(account) { $1.access } }
        #expect(await vault.reads == 0 && new.connected == [account])
        await new.keep(account)
        #expect(try await new.ask(account) { $1.access } == "b")
        #expect(await vault.reads == 2)
        await vault.lock()
        let next = OnlineAccounts(defaults: defaults, vault: vault, owner: "next", load: answer)
        await #expect(throws: OnlineError.updated) { try await next.ask(account) { $1.access } }
        try await next.add(Self.tokens(), from: .gmail)
        #expect(try await next.ask(account) { $1.access } == "a")
        #expect(next.connected == [account] && next.problem == nil)
        // The new key goes. Those of the earlier builds cannot, and the user is told.
        #expect(await next.signOutOfAll() == [OnlineAccounts.leftover])
        #expect(await next.hasLeftover())
        #expect(await vault.keys.keys.sorted() == ["\(account.id) new", "\(account.id) old"])
        #expect(next.connected.isEmpty && next.problem == OnlineAccounts.leftover)
        // The tests are signed too, if only for this Mac.
        #expect(!KeyOwner.current.isEmpty)
    }

    @Test func keepsASignInOfVersion111() async throws {
        let vault = TestVault()
        let account = OnlineAccount(provider: .gmail, address: "a@example.com")
        try await OnlineAccounts(defaults: defaults, vault: TestVault(), owner: "old") { _ in (Data(), 0) }
            .add(Self.tokens(), from: .gmail)
        await vault.put("r1", as: account.id)
        let new = OnlineAccounts(defaults: defaults, vault: vault, owner: "new") { _ in
            (Data(#"{"access_token":"b","expires_in":3600}"#.utf8), 200)
        }
        await new.keep(account)
        #expect(try await new.ask(account) { $1.access } == "b")
        #expect(await vault.keys == ["\(account.id) new": "r1"])
        // Without the own key, that of the earlier version is left alone, because macOS would ask.
        #expect(await vault.remove("\(account.id) new"))
        await vault.put("r1", as: account.id)
        let again = OnlineAccounts(defaults: defaults, vault: vault, owner: "new") { _ in (Data(), 0) }
        await #expect(throws: OnlineError.signedOut) { try await again.ask(account) { $1.access } }
        // Without a key nothing can end the access at Google, and the user is told.
        #expect(await new.signOutOfAll() == [account.provider.stillHasAccess])
        #expect(await vault.keys.isEmpty)
    }

    @Test func oneSignInServesMailAndCalendarUntilSignOut() async throws {
        let vault = TestVault()
        let online = OnlineAccounts(defaults: defaults, vault: vault) { request in
            if request.url?.path() == "/token" { await vault.count() }
            return (Data(#"{"access_token":"b","refresh_token":"r2","expires_in":3600}"#.utf8), 200)
        }
        var changes = 0
        online.changes.append { changes += 1 }
        try await online.add(Self.tokens(expires: 0), from: .gmail)
        let account = OnlineAccount(provider: .gmail, address: "a@example.com")
        #expect(online.connected == [account] && online.services == ["Google"] && changes == 1)
        // Both ask at once, and the old pass has run out.
        async let first = online.ask(account) { $1.access }
        async let second = online.ask(account) { $1.access }
        #expect(try await [first, second] == ["b", "b"])
        #expect(await vault.renewals == 1)
        #expect(await vault.keys == ["\(account.id) \(KeyOwner.current)": "r2"])
        #expect(OnlineAccounts(defaults: defaults, vault: vault) { _ in (Data(), 0) }.connected == [account])
        await online.signOut(of: account)
        #expect(online.connected.isEmpty && changes == 2)
        #expect(await vault.keys.isEmpty)
        await #expect(throws: OnlineError.signedOut) { try await online.ask(account) { $1.access } }
    }

    @Test func readsEventsFromBothProviders() async throws {
        let load: OnlineClient.Load = { request in
            let url = try #require(request.url)
            #expect(OnlineClient.hosts.contains(url.host() ?? ""))
            let answer =
                switch url.path() {
                case "/calendar/v3/calendars/primary/events":
                    #"{"items":[{"id":"1","summary":"Review","hangoutLink":"https://meet.google.com/a","start":{"dateTime":"2026-12-23T10:00:00-05:00"},"end":{"dateTime":"2026-12-23T11:00:00-05:00"}},{"id":"2","start":{"date":"2026-12-25"},"end":{"date":"2026-12-26"}},{"id":"3","eventType":"workingLocation","start":{"date":"2026-12-25"},"end":{"date":"2026-12-26"}}]}"#
                case "/v1.0/me/calendarView":
                    #"{"value":[{"id":"1","subject":"Review","isAllDay":false,"onlineMeeting":{"joinUrl":"https://teams.microsoft.com/l/a"},"start":{"dateTime":"2026-12-23T15:00:00.0000000","timeZone":"UTC"},"end":{"dateTime":"2026-12-23T16:00:00.0000000","timeZone":"UTC"}},{"id":"2","subject":null,"isAllDay":true,"start":{"dateTime":"2026-12-25T00:00:00.0000000"},"end":{"dateTime":"2026-12-26T00:00:00.0000000"}},{"id":"3","isCancelled":true,"start":{"dateTime":"2026-12-25T00:00:00.0000000"},"end":{"dateTime":"2026-12-26T00:00:00.0000000"}}]}"#
                default: "{}"
                }
            return (Data(answer.utf8), 200)
        }
        let start = try Date("2026-12-23T15:00:00Z", strategy: .iso8601)
        let christmas = try #require(
            Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 25)))
        for provider in OnlineProvider.allCases {
            let client = OnlineClient(provider: provider, clientID: "id", load: load)
            let events = try await client.events(try Self.tokens(), in: DateInterval(start: start, duration: 604_800))
            #expect(events.map(\.title) == ["Review", "Untitled"])
            #expect(events.map(\.start) == [start, christmas] && events.map(\.isAllDay) == [false, true])
            #expect(events[0].end == start.addingTimeInterval(3600) && events[0].meeting != nil)
        }
        let refused = OnlineClient(provider: .gmail, clientID: "id") { _ in (Data(), 403) }
        await #expect(throws: OnlineError.notAllowed) {
            try await refused.events(try Self.tokens(), in: DateInterval(start: start, duration: 60))
        }
    }

    @Test func noticesARegistrationThatIsGone() async throws {
        func client(_ reason: String) -> OnlineClient {
            OnlineClient(provider: .gmail, clientID: "id") { _ in (Data(#"{"error":"\#(reason)"}"#.utf8), 400) }
        }
        try await client("invalid_grant").checkRegistration()
        for reason in ["invalid_client", "deleted_client"] {
            await #expect(throws: OnlineError.unavailable) { try await client(reason).checkRegistration() }
        }
    }

    @Test func namesWhyGoogleRefuses() async throws {
        func client(_ status: Int, _ answer: String) -> OnlineClient {
            OnlineClient(provider: .gmail, clientID: "id") { _ in (Data(answer.utf8), status) }
        }
        let (tokens, day) = (try Self.tokens(), DateInterval(start: .now, duration: 60))
        let account = OnlineAccount(provider: .gmail, address: "a@example.com")
        let off = client(403, #"{"error":{"details":[{"reason":"SERVICE_DISABLED"}]}}"#)
        await #expect(throws: OnlineError.serviceOff("Google Calendar")) {
            _ = try await off.events(tokens, in: day)
        }
        await #expect(throws: OnlineError.serviceOff("Gmail")) {
            _ = try await off.inbox(tokens, of: account, known: [])
        }
        let busy = client(403, #"{"error":{"errors":[{"reason":"rateLimitExceeded"}]}}"#)
        await #expect(throws: OnlineError.refused(429)) { _ = try await busy.events(tokens, in: day) }
        await #expect(throws: OnlineError.rejected("invalid_client")) {
            _ = try await client(401, #"{"error":"invalid_client"}"#).exchange("c", verifier: "v")
        }
        await #expect(throws: OnlineError.signedOut) {
            _ = try await client(400, #"{"error":"invalid_grant"}"#).renew("r")
        }
    }

    @Test func anEventInTwoCalendarsCountsOnce() {
        func event(_ id: String, _ title: String, _ start: Double) -> CalendarDroplet.Event {
            CalendarDroplet.Event(
                id: id, title: title, start: Date(timeIntervalSince1970: start), end: .distantFuture, isAllDay: false,
                color: .red, meeting: nil)
        }
        let merged = CalendarDroplet.merged(
            [event("mac", "Review", 100)], [event("online", "Review", 100), event("other", "Lunch", 50)])
        #expect(merged.map(\.id) == ["other", "mac"])
    }

    @Test func showsTheChosenMailAndCountsNoMessageTwice() async throws {
        var notices = 0
        let online = OnlineAccounts(defaults: defaults, vault: TestVault()) { _ in (Data(), 200) }
        let mail = MailDroplet(defaults: defaults, online: online) { _ in notices += 1 }
        let account = OnlineAccount(provider: .gmail, address: "a@example.com")
        try await online.add(Self.tokens(), from: .gmail)
        func message(_ id: String, _ age: Double) -> MailDroplet.Message {
            MailDroplet.Message(
                id: id, subject: "Sample", sender: "Ada", date: .now.addingTimeInterval(-age),
                account: account.address, page: account.page)
        }
        mail.update(account.id, total: 40, found: [message("1", 5), message("2", 1)])
        #expect(mail.latest(in: mail.source).map(\.id) == ["2", "1"])
        #expect(mail.unread == 40)
        #expect(notices == 0)
        mail.update(account.id, total: 41, found: [message("3", 0), message("2", 1)])
        #expect(notices == 1)
        mail.settings.source = account.id
        #expect(mail.source == account.id)
        mail.settings.hiddenOnline = [account.id]
        #expect(mail.source == MailDroplet.everything && mail.unread == 0)
        mail.settings.reset()
        #expect(mail.unread == 41)
        mail.settings.source = account.id
        await online.signOut(of: account)
        #expect(mail.source == MailDroplet.everything)
        #expect(mail.latest(in: mail.source).isEmpty)
    }

    @Test func theInboxPageFindsMessages() {
        func message(_ id: String, _ subject: String, isUnread: Bool = true, isImportant: Bool = false)
            -> MailDroplet.Message
        {
            MailDroplet.Message(
                id: id, subject: subject, sender: "Ada <a@example.com>", date: .now, account: "Work",
                isUnread: isUnread, isImportant: isImportant)
        }
        let all = [message("1", "Résumé", isImportant: true), message("2", "Lunch", isUnread: false)]
        func ids(_ search: String = "", isUnread: Bool = false, isImportant: Bool = false) -> [String] {
            MailDroplet.filtered(all, isUnread: isUnread, isImportant: isImportant, search: search).map(\.id)
        }
        #expect(ids() == ["1", "2"] && ids(isUnread: true) == ["1"] && ids(isImportant: true) == ["1"])
        #expect(ids("resume ada") == ["1"] && ids("work") == ["1", "2"] && ids("nothing").isEmpty)
        // Mail that was read already is not new.
        var notices = 0
        let mail = MailDroplet(defaults: defaults, online: OnlineAccounts(defaults: defaults)) { _ in notices += 1 }
        mail.settings.usesMailApp = true
        mail.update(total: 0, found: [])
        mail.update(total: 0, found: [all[1]])
        #expect(notices == 0 && mail.unread == 0)
    }

    @Test func previewsAreReadableAndTheirScriptHoldsOnlyNumbers() {
        #expect(
            MailDroplet.firstWords(of: "\u{200C}\u{034F} \u{00AD}\n Hello\t\tAda,\n\nsee you ") == "Hello Ada, see you")
        #expect(MailDroplet.firstWords(of: "👩‍💻 at work") == "👩‍💻 at work")
        #expect(MailDroplet.firstWords(of: String(repeating: "a", count: 500)).count == 160)
        #expect(MailDroplet.previewScript([1, 4, 27]).contains("in {1, 4, 27}"))
    }

    @Test func readsOlderMailPageByPage() async throws {
        // Three pages of one message each. The newest page is there already.
        let load: OnlineClient.Load = { request in
            let url = try #require(request.url)
            let query = url.query() ?? ""
            let answer =
                switch url.path() {
                case "/gmail/v1/users/me/messages":
                    if query.contains("pageToken=c") {
                        #"{"messages":[{"id":"g3"}]}"#
                    } else if query.contains("pageToken=b") {
                        #"{"messages":[{"id":"g2"}],"nextPageToken":"c"}"#
                    } else {
                        #"{"messages":[{"id":"g1"}],"nextPageToken":"b"}"#
                    }
                case "/gmail/v1/users/me/messages/g2": #"{"id":"g2","internalDate":"2000","labelIds":["UNREAD"]}"#
                case "/gmail/v1/users/me/messages/g3": #"{"id":"g3","internalDate":"1000","labelIds":["INBOX"]}"#
                default: "{}"
                }
            return (Data(answer.utf8), 200)
        }
        let online = OnlineAccounts(defaults: defaults, vault: TestVault(), load: load)
        let mail = MailDroplet(defaults: defaults, online: online) { _ in }
        mail.settings.usesMailApp = false
        try await online.add(Self.tokens(), from: .gmail)
        let account = OnlineAccount(provider: .gmail, address: "a@example.com")
        #expect(!mail.hasOlder(in: mail.source))
        mail.update(
            account.id, total: 0,
            found: [.init(id: "g1", subject: "", sender: "Ada", date: .now, account: "", isUnread: false)])
        await mail.loadOlder(in: mail.source)
        #expect(mail.latest(in: mail.source).map(\.id) == ["g1", "g2"] && mail.hasOlder(in: mail.source))
        await mail.loadOlder(in: mail.source)
        #expect(mail.latest(in: mail.source).map(\.id) == ["g1", "g2", "g3"])
        #expect(mail.latest(in: mail.source).map(\.isUnread) == [false, true, false])
        #expect(!mail.hasOlder(in: mail.source) && mail.pagesRead == 2)
        #expect(MailDroplet.script(from: 26).contains("set firstMessage to 26"))
    }

    @Test func anEndedPassIsRenewedAtOnce() async throws {
        let vault = TestVault()
        let online = OnlineAccounts(defaults: defaults, vault: vault) { _ in
            (Data(#"{"access_token":"b","expires_in":3600}"#.utf8), 200)
        }
        try await online.add(Self.tokens(), from: .gmail)
        let answer = try await online.ask(OnlineAccount(provider: .gmail, address: "a@example.com")) {
            if $1.access == "a" { throw OnlineError.refused(401) }
            return $1.access
        }
        #expect(answer == "b")
    }

    @Test func signInFollowsTheStandard() throws {
        // The example in RFC 7636.
        #expect(
            OnlineSignIn.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
                == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        #expect(OnlineSignIn.random().count == 43 && OnlineSignIn.random() != OnlineSignIn.random())
        let client = OnlineClient(provider: .gmail, clientID: "1-a.apps.googleusercontent.com") { _ in (Data(), 0) }
        let page = try #require(client.signInPage(state: "s", challenge: "c")?.absoluteString)
        #expect(page.contains("redirect_uri=com.googleusercontent.apps.1-a%3A%2Foauth&"))
        #expect(page.contains("code_challenge_method=S256") && page.contains("calendar.events.owned.readonly&"))
        let answer = { try #require(URL(string: "scheme:/oauth?" + $0)) }
        #expect(try OnlineClient.code(in: answer("code=x%2Fy&state=s"), state: "s") == "x/y")
        #expect(throws: OnlineError.unreadable) { try OnlineClient.code(in: answer("code=x&state=other"), state: "s") }
        #expect(throws: OnlineError.unreadable) { try OnlineClient.code(in: answer("code=x"), state: "s") }
        #expect(throws: OnlineError.cancelled) {
            try OnlineClient.code(in: answer("error=access_denied&state=s"), state: "s")
        }
    }

    @Test func readsUnreadMailFromBothProviders() async throws {
        let load: OnlineClient.Load = { request in
            let url = try #require(request.url)
            #expect(url.scheme == "https" && OnlineClient.hosts.contains(url.host() ?? ""))
            let answer =
                switch url.path() {
                case "/token", "/common/oauth2/v2.0/token": #"{"access_token":"a","expires_in":3600}"#
                case "/gmail/v1/users/me/labels/INBOX": #"{"messagesUnread":7}"#
                case "/gmail/v1/users/me/messages":
                    url.query()?.contains("UNREAD") == true
                        ? #"{"messages":[{"id":"g1"}]}"# : #"{"messages":[{"id":"g2"},{"id":"g1"}]}"#
                case "/gmail/v1/users/me/messages/g2":
                    #"{"id":"g2","internalDate":"1700000001000","payload":{"headers":[{"name":"From","value":"Bo"}]}}"#
                case "/gmail/v1/users/me/messages/g1":
                    #"{"id":"g1","internalDate":"1700000000000","labelIds":["IMPORTANT"],"payload":{"headers":[{"name":"From","value":"Ada <a@example.com>"},{"name":"Subject","value":"Hi"},{"name":"Message-Id","value":"<m1@example.com>"}]}}"#
                case "/v1.0/me/mailFolders/inbox": #"{"unreadItemCount":3}"#
                case "/v1.0/me/mailFolders/inbox/messages":
                    #"{"value":[{"id":"o2","isRead":true,"receivedDateTime":"2023-11-14T22:13:21Z"},{"id":"o1","isRead":false,"importance":"high","subject":"Hi","from":{"emailAddress":{"name":"Ada"}},"receivedDateTime":"2023-11-14T22:13:20Z","internetMessageId":"<m1@example.com>","webLink":"https://outlook.live.com/x"}]}"#
                default: "{}"
                }
            return (Data(answer.utf8), 200)
        }
        for (provider, unread) in [(OnlineProvider.gmail, 7), (.outlook, 3)] {
            let client = OnlineClient(provider: provider, clientID: "id", load: load)
            let account = OnlineAccount(provider: provider, address: "a@example.com")
            let found = try await client.inbox(try await client.renew("key"), of: account, known: [])
            #expect(found.unread == unread)
            #expect(found.messages.map(\.isUnread) == [false, true])
            let message = try #require(found.messages.last)
            #expect(message.isImportant)
            #expect(message.id == "m1@example.com" && message.name == "Ada" && message.subject == "Hi")
            #expect(message.date == Date(timeIntervalSince1970: 1_700_000_000))
            #expect(message.url?.scheme == "https")
        }
    }

    @Test func aCancelledKeyAsksForANewSignIn() async {
        let refused = OnlineClient(provider: .outlook, clientID: "id") { _ in
            (Data(#"{"error":"invalid_grant"}"#.utf8), 400)
        }
        await #expect(throws: OnlineError.signedOut) { try await refused.renew("old") }
        let broken = OnlineClient(provider: .outlook, clientID: "id") { _ in (Data(), 503) }
        await #expect(throws: OnlineError.refused(503)) { try await broken.renew("old") }
    }

    @Test func calendarShowsWholeWeeks() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        calendar.firstWeekday = 1
        func day(_ month: Int, _ day: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12)))
        }
        let month = CalendarDroplet.days(of: .month, around: try day(12, 23), calendar: calendar)
        #expect(month.count == 35)
        #expect(month.first == calendar.startOfDay(for: try day(11, 29)))
        // Clocks change in this week, and every day still counts once.
        let week = CalendarDroplet.days(of: .week, around: try day(11, 1), calendar: calendar)
        #expect(week.map { calendar.component(.day, from: $0) } == [1, 2, 3, 4, 5, 6, 7])
        let midnight = calendar.startOfDay(for: try day(12, 24))
        let evening = CalendarDroplet.Event(
            id: "1", title: "Sample", start: midnight.addingTimeInterval(-3600), end: midnight, isAllDay: false,
            color: .red, meeting: nil)
        #expect(CalendarDroplet.events([evening], on: try day(12, 23), calendar: calendar).count == 1)
        #expect(CalendarDroplet.events([evening], on: try day(12, 24), calendar: calendar).isEmpty)
    }

    @Test func runsScriptsAwayFromTheMainThread() async {
        for turn in 1...50 {
            let value = await ScriptRunner.shared.execute("return {\(turn), \"a\", true, {}}")
            #expect(value?.items.count == 4)
            #expect(value?.items.first?.intValue == turn)
            #expect(value?.items[1].stringValue == "a")
            #expect(value?.items[2].booleanValue == true)
            #expect(value?.items[3].items.isEmpty == true)
        }
        #expect(await ScriptRunner.shared.execute("error \"no\"") == nil)
        #expect(await ScriptRunner.shared.execute("this is not a script") == nil)
    }

    @Test func positionRunsOnBetweenTwoLooks() {
        var track = MediaSource.Track(title: "Song", artist: "", duration: 100, position: 90, isPlaying: true)
        let now = Date.now
        #expect(track.position(at: now.addingTimeInterval(4), checkedAt: now) == 94)
        #expect(track.position(at: now.addingTimeInterval(40), checkedAt: now) == 100)
        track.isPlaying = false
        #expect(track.position(at: now.addingTimeInterval(4), checkedAt: now) == 90)
    }

    @Test func aPlayerThatOnlyGoesOnChangesNothing() {
        let now = Date.now
        let old = MediaSource.Track(title: "Song", artist: "", duration: 100, position: 10, isPlaying: true)
        func isAsExpected(_ change: (inout MediaSource.Track) -> Void) -> Bool {
            var new = old
            new.position = 14
            change(&new)
            return MediaSource.isAsExpected([.music: [new]], after: [.music: [old]], since: now - 4, now: now)
        }
        #expect(isAsExpected { _ in })
        #expect(!isAsExpected { $0.position = 40 })
        #expect(!isAsExpected { $0.position = 10 })
        #expect(!isAsExpected { $0.isPlaying = false })
        #expect(!isAsExpected { $0.title = "Next" })
        #expect(!MediaSource.isAsExpected([:], after: [.music: [old]], since: now, now: now))
    }

    @Test func readsWhatAYouTubePageReports() {
        let tab = MediaSource.Tab(window: 1, index: 2)
        let live = #"{"title":"Song","artist":"Band","duration":null,"position":3.5,"playing":true}"#
        let track = MediaSource.pageTrack(reply: live, pageTitle: "", tab: tab)
        #expect(track?.title == "Song")
        #expect(track?.duration == 0)
        #expect(track?.isPlaying == true)
        let wild = #"{"title":"","artist":"","duration":1e300,"position":-5,"playing":true}"#
        #expect(MediaSource.pageTrack(reply: wild, pageTitle: "", tab: tab)?.duration == 1_000_000)
        #expect(MediaSource.pageTrack(reply: wild, pageTitle: "", tab: tab)?.position == 0)
        // Without permission for JavaScript only the title is known.
        let title = MediaSource.pageTrack(reply: "", pageTitle: "(3) Clip - YouTube", tab: tab)
        #expect(title?.title == "Clip")
        #expect(title?.isControllable == false)
        #expect(MediaSource.pageTrack(reply: "none", pageTitle: "Clip - YouTube", tab: tab) == nil)
    }

    @Test func onlyWhatPlaysCountsWhenTheBrowserShowsNoMoreThanTitles() {
        func tab(_ title: String, inFront: Bool = false) -> MediaSource.Track {
            MediaSource.Track(
                title: title, artist: "", duration: 0, position: 0, isPlaying: false, isControllable: false,
                isInFront: inFront)
        }
        func playing(_ tabs: [MediaSource.Track], _ last: [MediaSource.Track], sound: Bool = true) -> [String] {
            MediaSource.sorted(tabs, last: last, hasSound: sound).filter(\.isPlaying).map(\.title)
        }
        #expect(playing([tab("Old"), tab("New", inFront: true)], [], sound: false) == [])
        #expect(playing([tab("Old"), tab("New", inFront: true)], []) == ["New"])
        // Looking at another tab changes nothing, but opening another video does.
        let before = MediaSource.sorted([tab("Old", inFront: true), tab("Other")], last: [], hasSound: true)
        #expect(playing([tab("Old"), tab("Other", inFront: true)], before) == ["Old"])
        #expect(playing([tab("Old"), tab("Next", inFront: true)], before) == ["Next"])
        // A page that answers knows better than the sound.
        let page = MediaSource.Track(title: "Page", artist: "", duration: 9, position: 1, isPlaying: true)
        #expect(playing([tab("Old", inFront: true), page], []) == ["Page"])
    }

    @Test func onlyRealVideosLeadToAPicture() async throws {
        func id(_ page: String) -> String? { VideoPicture.id(in: page) }
        #expect(id("https://www.youtube.com/watch?list=a&v=abcDEF_12-3&t=4s") == "abcDEF_12-3")
        #expect(id("https://www.youtube.com/shorts/abcDEF_12-3") == "abcDEF_12-3")
        #expect(id("https://music.youtube.com/") == nil && id("") == nil)
        #expect(
            id("https://www.youtube.com/watch?v=../../secret") == nil && id("https://www.youtube.com/watch?v=a") == nil)
        #expect(VideoPicture.address(of: "abcDEF_12-3")?.host() == "i.ytimg.com")
    }

    @Test func optionsCloseOnTheWayToAnotherPage() {
        let navigation = Navigation()
        navigation.route = .place(.mail)
        navigation.showsOptions = true
        navigation.route = .place(.mail)
        #expect(navigation.showsOptions)
        navigation.route = .place(.calendar)
        #expect(!navigation.showsOptions)
    }

    @Test func theCardLeavesHomeWhileNothingPlays() {
        let music = MusicDroplet(defaults: defaults)
        #expect(!music.hasContent)
        music.settings.keepsCard = true
        #expect(music.hasContent)
    }

    @Test func soundOfUnknownAppsIsSilence() {
        #expect(SoundOutput.isActive(in: ["test.app.that.does.not.exist"]) != true)
    }

    @Test func everyAppearanceChoiceIsRememberedAndCanBeReset() {
        let settings = AppearanceSettings(defaults: defaults)
        settings.theme = .custom
        settings.customBase = .dark
        settings.backdrop = .aurora
        settings.density = 0.2
        settings.accentHex = "3B82F6"
        settings.tintHex = "102030"
        settings.islandTintHex = "405060"
        settings.islandBackdrop = .solid
        settings.islandDensity = 0.9
        settings.keepsIslandDark = false
        settings.surface = 1.5
        settings.border = 0
        settings.shadow = 0.5
        settings.corners = 0.4
        settings.motion = .subtle
        let reloaded = AppearanceSettings(defaults: defaults)
        #expect(reloaded.values == settings.values)
        #expect(reloaded.values.accent.hex == "3B82F6")
        reloaded.reset()
        #expect(AppearanceSettings(defaults: defaults).values == AppearancePreferences())
        #expect(Color(hex: "nope") == nil)
    }

    @Test func onlyCustomUsesTheFineControls() {
        var values = AppearancePreferences()
        values.corners = 0.4
        values.islandBackdrop = .solid
        values.customBase = .dark
        for theme in [Theme.system, .light, .dark] {
            values.theme = theme
            #expect(values.base == theme)
            #expect(values.look.radius(10) == 10)
            #expect(values.look.island == values.look.window)
        }
        values.theme = .custom
        #expect(values.base == .dark)
        #expect(values.look.radius(10) == 4)
        #expect(values.look.island.backdrop == .solid)
    }

    @Test func resetRestoresEverySettingAndKeepsContent() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = makeContainer()
        container.general.showsMenuBarIcon = false
        container.tools.timer.settings.minutes = [1, 1, 900, 45]
        #expect(container.tools.timer.settings.values.choices == [1, 45])
        container.tools.battery.settings.warnsWhenLow = false
        container.appearance.theme = .dark
        container.shortcuts.set(nil, for: .history)
        container.island.settings.opensOnHover = false
        container.droplets.setEnabled(false, "battery")
        container.droplets.move("mail", beside: "timer", after: false)
        container.droplets.setColumns(3, "timer")
        container.island.settings.width = 900
        container.island.savePreset(named: "Mine")
        container.integrations.mail.settings.minutes = 15
        container.integrations.music.settings.skippedSites = [.youTube]
        container.integrations.music.settings.sources = [.safari]
        container.integrations.mail.settings.usesMailApp = true
        container.integrations.calendar.settings.usesMac = true
        container.storage?.clipboard.settings.retentionDays = 0
        container.storage?.captureSettings.language = "de-DE"
        container.storage?.captureSettings.screenshotFolder = Data([1])
        container.resetSettings()
        // A second container reads what was saved, not what is in memory.
        let again = makeContainer()
        for container in [container, again] {
            // Follows the Mac, which may be in Low Power Mode right now.
            container.appearance.savesPower = false
            #expect(container.general.values == GeneralPreferences())
            #expect(container.tools.timer.settings.values == TimerPreferences())
            #expect(container.tools.battery.settings.values == BatteryPreferences())
            #expect(container.appearance.values == AppearancePreferences())
            #expect(container.shortcuts.shortcuts[.history] == AppCommand.history.defaultShortcut)
            #expect(container.island.settings.values == IslandPreferences())
            #expect(container.island.currentPreset == .balanced)
            #expect(container.droplets.unused.map(\.info.id) == ["apps", "mail"])
            #expect(container.droplets.columns["timer"] == 1)
            // The connections stay, and nothing else.
            #expect(
                container.integrations.mail.settings.usesMailApp && container.integrations.calendar.settings.usesMac)
            #expect(container.integrations.music.settings.sources == [.safari])
            #expect(container.integrations.music.settings.skippedSites.isEmpty)
            #expect(container.storage?.clipboard.settings.retentionDays == 0)
            #expect(container.storage?.captureSettings.language == nil)
            #expect(container.storage?.captureSettings.screenshotFolder == Data([1]))
        }
    }

    @Test func uninstallingLeavesNothingBehindAndTouchesNoOtherFile() async throws {
        let files = FileManager.default
        let base = directory.appending(path: "Home")
        let (caches, own) = (base.appending(path: "Caches"), base.appending(path: "Own"))
        for folder in [caches, own] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
        defer { try? files.removeItem(at: directory) }
        let file = own.appending(path: "a.txt")
        try Data("a".utf8).write(to: file)
        try Data("b".utf8).write(to: caches.appending(path: "b"))
        try files.createSymbolicLink(at: caches.appending(path: "link"), withDestinationURL: own)
        let container = AppContainer(
            dataDirectory: base.appending(path: "Data"), defaults: defaults, pasteboard: .withUniqueName(),
            loginItem: FakeLoginItem(status: .disabled), installation: Installation(app: file, folders: [caches]))
        container.general.savesPower = true
        #expect(files.fileExists(atPath: container.dataDirectory.path()))
        #expect(container.erase())
        #expect(try files.contentsOfDirectory(atPath: base.path()).sorted() == ["Caches", "Own"])
        #expect(try files.contentsOfDirectory(atPath: caches.path()).isEmpty)
        #expect(try String(contentsOf: file, encoding: .utf8) == "a")
        #expect(!GeneralSettings(defaults: defaults).savesPower)
    }

    /// Lifecycle test B: macOS may still grant every permission, and still nothing connects.
    @Test func newDataConnectsNothing() async {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = makeContainer()
        let (calendar, mail, music) = (
            container.integrations.calendar, container.integrations.mail, container.integrations.music
        )
        #expect(!calendar.settings.usesMac && !mail.settings.usesMailApp && music.settings.sources.isEmpty)
        #expect(!calendar.showsMac && !calendar.isReady && !mail.hasMailbox && mail.sources.isEmpty)
        #expect(MediaSource.allCases.allSatisfy { music.state(of: $0).connection != .connected })
        #expect(calendar.macConnection == .off("Not connected") && mail.macConnection == .off("Not connected"))
        #expect(container.integrations.online.connected.isEmpty)
    }

    /// Lifecycle test C: an update keeps the data, the settings and what was connected.
    @Test func anUpdateKeepsDataAndConnections() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        // What 1.1.2 left: it saved no value that was still the first one.
        defaults.set(true, forKey: "onboardingFinished")
        defaults.set(false, forKey: "mailUseApp")
        let first = makeContainer()
        await first.storage?.notes.load()
        first.storage?.clipboard.copyText("Sample")
        #expect(first.storage?.notes.insertCopy(inNewNote: true) == true)
        first.storage?.notes.saveNow()
        first.general.savesPower = true
        #expect(first.integrations.calendar.settings.usesMac && !first.integrations.mail.settings.usesMailApp)
        #expect(first.integrations.music.settings.sources == Set(MediaSource.allCases))
        first.integrations.calendar.disconnectMac()
        first.integrations.music.disconnect(.chrome)
        let again = makeContainer()
        #expect(again.general.savesPower && again.onboarding.isFinished)
        await again.storage?.notes.load()
        #expect(again.storage?.notes.notes.count == 1)
        // What was disconnected stays disconnected.
        #expect(!again.integrations.calendar.settings.usesMac)
        #expect(again.integrations.music.settings.sources == [.music, .spotify, .safari])
    }

    @Test func aReinstalledCopyIsNoticed() {
        defer { try? FileManager.default.removeItem(at: directory) }
        func copy(_ build: Int, _ file: Int?) -> Installation {
            Installation(app: directory, folders: [], build: build, file: file)
        }
        #expect(copy(47, 1).origin(on: directory, defaults) == .fresh)
        defaults.set(true, forKey: "onboardingFinished")
        // Data of 1.1.2, which remembered nothing.
        #expect(copy(47, 1).origin(on: directory, defaults) == .unknown)
        copy(47, 1).remember(in: defaults)
        #expect(copy(47, 1).origin(on: directory, defaults) == .same)
        // Homebrew updates in place, others put a newer copy there.
        #expect(copy(48, 1).origin(on: directory, defaults) == .same)
        #expect(copy(48, 2).origin(on: directory, defaults) == .updated)
        #expect(copy(47, 2).origin(on: directory, defaults) == .unknown)
        #expect(copy(46, 2).origin(on: directory, defaults) == .unknown)
        #expect(copy(47, nil).origin(on: directory, defaults) == .same)
    }

    /// Lifecycle tests A and D: afterwards the next start is like the first one.
    @Test func afterErasingTheNextStartIsTheFirst() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let installation = Installation(app: directory, folders: [], build: 47, file: 1)
        defaults.set(true, forKey: "onboardingFinished")
        let container = makeContainer()
        installation.remember(in: defaults)
        #expect(await container.storage?.database.isIntact() == true)
        #expect(container.integrations.calendar.settings.usesMac)
        #expect(container.erase())
        #expect(installation.origin(on: directory, defaults) == .fresh)
        let next = makeContainer()
        #expect(!next.onboarding.isFinished && !next.integrations.calendar.settings.usesMac)
        #expect(next.integrations.music.settings.sources.isEmpty && next.problem == nil)
    }

    /// Lifecycle test E, without asking macOS for anything.
    @Test func aPermissionAloneOrASwitchAloneIsNoConnection() {
        let online = OnlineAccounts(defaults: defaults, vault: TestVault()) { _ in (Data(), 0) }
        let calendar = CalendarDroplet(defaults: defaults, online: online) { _ in }
        #expect(calendar.connectionProblems.isEmpty)
        calendar.settings.usesMac = true
        #expect(!calendar.showsMac && calendar.macConnection == .problem("Not allowed yet"))
        #expect(calendar.connectionProblems.map(\.name) == ["Apple Calendar"])
        calendar.disconnectMac()
        #expect(calendar.connectionProblems.isEmpty && calendar.store == nil)
        for (access, expected) in [
            (Automation.Access.denied, MediaState.denied), (.undecided, .undecided), (.notRunning, .closed),
        ] {
            func state(isUsed: Bool) -> MediaState {
                MediaState(
                    isAvailable: true, isInstalled: true, isUsed: isUsed, access: access, isBrowser: true,
                    canControl: nil)
            }
            #expect(state(isUsed: true) == expected && state(isUsed: false) == .off)
        }
        #expect(
            MediaState(
                isAvailable: true, isInstalled: true, isUsed: false, access: .granted, isBrowser: false,
                canControl: nil) == .off)
    }

    @Test func signingOutSaysWhatTheProviderAnswered() async throws {
        let account = OnlineAccount(provider: .gmail, address: "a@example.com")
        for (status, answer, isEnded) in [
            (200, "", true), (400, #"{"error":"invalid_token"}"#, true), (503, "", false), (0, "", false),
        ] {
            let vault = TestVault()
            let online = OnlineAccounts(defaults: defaults, vault: vault) { request in
                #expect(request.url?.absoluteString == "https://oauth2.googleapis.com/revoke")
                guard status > 0 else { throw URLError(.notConnectedToInternet) }
                return (Data(answer.utf8), status)
            }
            try await online.add(Self.tokens(), from: .gmail)
            let open = await online.signOutOfAll()
            // The key goes in any case.
            #expect(await vault.keys.isEmpty && online.connected.isEmpty)
            #expect(open == (isEnded ? [] : [account.provider.stillHasAccess]))
            #expect((online.confirmation != nil) == isEnded && (online.problemPage == nil) == isEnded)
        }
    }

    @Test func keysWithoutTheirDataAreRemoved() async throws {
        let vault = TestVault()
        for name in ["gmail:a@example.com mine", "gmail:a@example.com other", "gmail:b@example.com"] {
            await vault.put("r1", as: name)
        }
        let online = OnlineAccounts(defaults: defaults, vault: vault, owner: "mine") { _ in (Data(), 200) }
        await online.removeOrphans()
        // Reading or deleting those of other builds would make macOS ask or refuse.
        #expect(await vault.keys.keys.sorted() == ["gmail:a@example.com other", "gmail:b@example.com"])
        #expect(await vault.reads == 1 && online.confirmation != nil)
        #expect(await online.hasLeftover())
        // The key of a connected account stays.
        try await online.add(Self.tokens(), from: .gmail)
        await online.removeOrphans()
        #expect(await vault.keys["gmail:a@example.com mine"] == "r1")
    }

    @Test func aDamagedDatabaseIsReported() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 8192).write(to: directory.appending(path: AppDatabase.fileName))
        let container = makeContainer()
        #expect(container.storage == nil)
        #expect(await container.findProblems().first?.title == container.problem?.message)
        // A complete reset gets out of it.
        #expect(container.erase())
        #expect(makeContainer().problem == nil)
    }

    @Test func throwawayDataHasNoInstallation() {
        let container = AppContainer.live(arguments: [AppContainer.temporaryDataArgument])
        defer {
            try? FileManager.default.removeItem(at: container.dataDirectory)
            // It has the name of the folder.
            container.defaults.removePersistentDomain(forName: container.dataDirectory.lastPathComponent)
        }
        #expect(container.installation == nil)
    }

    @Test func presetsChangeTheIslandAndKeepTheUsersOwn() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = makeContainer()
        let (island, droplets) = (container.island, container.droplets)
        for preset in IslandPreset.builtIn {
            island.apply(preset)
            #expect(island.currentPreset == preset)
        }
        #expect(island.settings.ownPreset == nil)
        island.settings.width = 700
        droplets.setColumns(3, "calendar")
        #expect(island.currentPreset == nil)
        let own = island.arrangement
        island.apply(.balanced)
        #expect(island.settings.ownPreset == own)
        island.apply(own)
        #expect(island.arrangement == own)

        #expect(!island.savePreset(named: "minimal"))
        #expect(!island.savePreset(named: "  "))
        #expect(island.savePreset(named: " Work "))
        #expect(island.currentPreset?.name == "Work")
        let again = makeContainer()
        #expect(again.island.currentPreset?.name == "Work")
        #expect(again.island.arrangement == own)
        for number in 2...IslandManager.presetLimit { #expect(again.island.savePreset(named: "\(number)")) }
        #expect(!again.island.savePreset(named: "One too many"))
        #expect(again.island.savePreset(named: "work"))
        again.island.deletePreset(try #require(again.island.settings.savedPresets.first))
        #expect(again.island.settings.savedPresets.count == IslandManager.presetLimit - 1)
    }

    @Test func anExistingLayoutSurvivesTheUpdate() {
        defer { try? FileManager.default.removeItem(at: directory) }
        defaults.set(["battery"], forKey: "disabledDroplets")
        let container = makeContainer()
        #expect(container.droplets.unused.map(\.info.id) == ["battery"])
        #expect(container.droplets.columns["calendar"] == 1)
    }

    @Test func writingTheSameValueIsNoChange() {
        let settings = GeneralSettings(defaults: defaults)
        var changes = 0
        withObservationTracking {
            _ = settings.showsMenuBarIcon
        } onChange: {
            MainActor.assumeIsolated { changes += 1 }
        }
        settings.showsMenuBarIcon = true
        #expect(changes == 0)
        settings.showsMenuBarIcon = false
        #expect(changes == 1)
    }

    @Test func everySettingsPageHasOnePlace() {
        #expect(SettingsView.Category.allCases.flatMap(\.pages) == SettingsView.Page.allCases)
    }

    @Test func aRetinaPictureKeepsItsSizeInPoints() throws {
        let context = try #require(
            CGContext(
                data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        let png = try #require(AreaCapture.png(of: image, size: CGSize(width: 100, height: 50)))
        let picture = try #require(NSBitmapImageRep(data: png))
        #expect(picture.pixelsWide == 200 && abs(picture.size.width - 100) < 1 && abs(picture.size.height - 50) < 1)
    }

    @Test func legalTextsComeWithTheApp() {
        #expect(Document.privacy.paragraphs.count > 10)
        let licenses = Document.licenses.paragraphs.joined()
        #expect(licenses.contains("GRDB.swift") && licenses.contains("WITHOUT WARRANTY OF ANY KIND"))
    }

    @Test func settingsOfOlderVersionsStillLoad() {
        // The names and types that version 0.2 saved, with one value that no longer makes sense.
        defaults.set("dark", forKey: "theme")
        defaults.set("mist", forKey: "backdrop")
        defaults.set(true, forKey: "clipboardEnabled")
        defaults.set(["com.example.one"], forKey: "clipboardIgnoredApps")
        defaults.set(["music"], forKey: "mediaSources")
        defaults.set(["screen": "off"], forKey: "islandStyles")
        #expect(AppearanceSettings(defaults: defaults).theme == .dark)
        #expect(AppearanceSettings(defaults: defaults).backdrop == .frosted)
        #expect(ClipboardSettings(defaults: defaults).isEnabled)
        #expect(ClipboardSettings(defaults: defaults).ignoredApps == ["com.example.one"])
        #expect(MusicSettings(defaults: defaults).sources == [.music])
        #expect(IslandSettings(defaults: defaults).values.style(for: "screen") == .off)
    }

    @Test func reduceMotionWinsOverTheMotionSetting() {
        #expect(MotionLevel.full.reduced(true) == .subtle)
        #expect(MotionLevel.off.reduced(true) == .off)
        #expect(MotionLevel.full.reduced(false) == .full)
        #expect(MotionLevel.off.island(opens: true) == nil)
    }

    @Test func overlappingEventsStandSideBySide() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 23)))
        func event(_ id: String, _ from: Double, _ to: Double) -> (id: String, start: Date, end: Date) {
            (id, day.addingTimeInterval(from * 3600), day.addingTimeInterval(to * 3600))
        }
        let places = TimelinePlace.places(
            [event("late", 14, 14.1), event("a", 9, 11), event("b", 10, 12), event("c", 11, 12)], on: day,
            calendar: calendar)
        #expect(places.map(\.id) == ["a", "b", "c", "late"])
        #expect(places.map(\.lane) == [0, 1, 0, 0] && places.map(\.lanes) == [2, 2, 2, 1])
        // A short event keeps room for its title, and a long one stays inside its day.
        #expect(places[3].bottom == 14.5)
        let night = TimelinePlace.places([event("night", -2, 30)], on: day, calendar: calendar)
        #expect(night.map(\.top) == [0] && night.map(\.bottom) == [24])
        // The clock jumps from 2 to 3 on this day, and noon still stands at 12.
        let spring = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let noon = try #require(calendar.date(bySettingHour: 12, minute: 0, second: 0, of: spring))
        let place = TimelinePlace.places(
            [("noon", noon, noon.addingTimeInterval(3600))], on: spring, calendar: calendar)
        #expect(place.first?.top == 12)
        #expect(BoardSpan.agenda.days(around: day, calendar: calendar).count == BoardSpan.agendaDays)
        #expect(calendar.component(.month, from: BoardSpan.month.turn(day, by: 1, calendar: calendar)) == 1)
    }

    /// Nothing here touches a calendar: the event is never saved.
    @Test func aDraftChangesOnlyWhatTheUserChanged() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var draft = EventDraft(from: start)
        #expect(!draft.isComplete)
        draft.title = " Review "
        draft.calendarID = "1"
        draft.move(to: start.addingTimeInterval(7200))
        #expect(draft.isComplete && draft.end == start.addingTimeInterval(10800))
        let event = EKEvent(eventStore: EKEventStore())
        (event.location, event.notes) = ("Room 4", "Old")
        draft.place = "Room 4"
        CalendarDroplet.fill(event, from: draft)
        #expect(event.title == "Review" && event.location == "Room 4" && event.notes == nil)
        #expect(event.startDate == draft.start && event.endDate == draft.end)
        let droplet = CalendarDroplet(defaults: defaults, online: OnlineAccounts(defaults: defaults)) { _ in }
        #expect(!droplet.canWrite)
        #expect(throws: EventProblem.self) { try droplet.save(draft, laterToo: false) }
    }

    /// Nothing here touches a calendar: the event is never saved.
    @Test func aDraftKeepsRulesItDoesNotKnow() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let event = EKEvent(eventStore: EKEventStore())
        var draft = EventDraft(from: start)
        (draft.repeats, draft.lastDay, draft.alarm) = (.fortnightly, start.addingTimeInterval(8_640_000), .before(15))
        CalendarDroplet.fill(event, from: draft)
        let rule = try #require(event.recurrenceRules?.first)
        #expect(rule.frequency == .weekly && rule.interval == 2 && rule.recurrenceEnd?.endDate != nil)
        #expect(EventRepeat(event.recurrenceRules) == .fortnightly && event.alarms?.first?.relativeOffset == -900)
        // Weekdays, made in another app.
        let days = [EKWeekday.monday, .friday].map { EKRecurrenceDayOfWeek($0) }
        event.recurrenceRules = [
            EKRecurrenceRule(
                recurrenceWith: .weekly, interval: 1, daysOfTheWeek: days, daysOfTheMonth: nil, monthsOfTheYear: nil,
                weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        ]
        event.alarms = [EKAlarm(relativeOffset: 0), EKAlarm(relativeOffset: -60)]
        draft.read(event)
        #expect(draft.repeats == .custom && draft.alarm == .custom)
        draft.title = "New"
        CalendarDroplet.fill(event, from: draft)
        #expect(event.recurrenceRules?.first?.daysOfTheWeek?.count == 2 && event.alarms?.count == 2)
        (draft.repeats, draft.alarm) = (.never, .none)
        CalendarDroplet.fill(event, from: draft)
        #expect(!event.hasRecurrenceRules && event.alarms?.isEmpty != false)
    }

    @Test func anotherTimeZoneKeepsTheClock() throws {
        let (york, berlin) = (
            try #require(TimeZone(identifier: "America/New_York")), try #require(TimeZone(identifier: "Europe/Berlin"))
        )
        var draft = EventDraft(from: try Date("2026-12-23T14:00:00Z", strategy: .iso8601))
        draft.zone = york
        draft.change(to: berlin)
        // Nine in the morning in both.
        #expect(draft.start == (try Date("2026-12-23T08:00:00Z", strategy: .iso8601)))
        #expect(draft.end.timeIntervalSince(draft.start) == 3600 && berlin.label.hasPrefix("Berlin ("))
        #expect(EventAlarm.before(60).text(isAllDay: false).contains("1 hour"))
    }

    @Test func commandsAreFoundByTheStartOfTheirWords() {
        func rank(_ query: String, _ title: String, _ words: String = "") -> Int? {
            Command.rank(query, title: title, words: words)
        }
        #expect(rank("cal", "Calendar Settings") == 0)
        #expect(rank("CÁL set", "Calendar Settings") == 0)
        #expect(rank("open mon", "Open System Monitor") == 1)
        #expect(rank("settings", "Calendar Settings") == 2)
        #expect(rank("google", "Calendar Settings", "google outlook") == 3)
        #expect(rank("endar", "Calendar Settings") == nil)
        #expect(rank("calendar mail", "Calendar Settings") == nil)
    }

    @Test func theCommandSearchFindsPagesResultsAndNotes() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = makeContainer()
        #expect(Set(container.commands.map(\.id)).count == container.commands.count)
        #expect(!container.commands.contains { $0.title == "New Event" })
        #expect(container.answers(to: "3*4").map(\.title) == ["= 12"])
        #expect(container.answers(to: "calendar").isEmpty)
        var ran: [String] = []
        let model = PaletteModel { _ in [] }
        model.open(
            ["Open Notes", "Notes Settings"].map { title in
                Command(id: title, title: title, detail: "", symbol: "star") {
                    // It closes first.
                    ran.append(model.isOpen ? "still open" : title)
                }
            })
        model.query = "notes"
        #expect(model.found.map(\.title) == ["Notes Settings", "Open Notes"])
        model.move(by: 5)
        model.run()
        #expect(ran == ["Open Notes"])
        model.query = "nothing"
        model.run()
        #expect(ran.count == 1 && model.selection == 0)
    }
}
