import AppKit
import Carbon.HIToolbox
import DropletKit
import PersistenceKit
import PlatformKit
import SwiftUI
import Testing

@testable import AppShell
@testable import BuiltInDroplets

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
        defer { try? FileManager.default.removeItem(at: container.dataDirectory) }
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
        let timer = TimerDroplet { didFinish = true }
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
        let droplet = BatteryDroplet { title, _, _ in notices.append(title) }
        droplet.update(BatteryState(percent: 22, isCharging: false, isPluggedIn: false))
        droplet.update(BatteryState(percent: 21, isCharging: false, isPluggedIn: false))
        #expect(notices.isEmpty)
        droplet.update(BatteryState(percent: 20, isCharging: false, isPluggedIn: false))
        droplet.update(BatteryState(percent: 20, isCharging: true, isPluggedIn: true))
        #expect(notices == ["Battery low, 20%", "Charging, 20%"])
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
}
