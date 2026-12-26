import AppKit
import BuiltInDroplets
import CalculatorKit
import CaptureKit
import CleanKit
import ClipboardKit
import CoreKit
import DesignSystem
import DropletKit
import IslandKit
import NotesKit
import Observation
import PersistenceKit
import PlatformKit
import SwiftUI
import TrayKit

/// The composition root: the only place that creates services and connects them.
@Observable
public final class AppContainer {
    /// Runs the app on throwaway data and a private pasteboard, for UI tests.
    public static let temporaryDataArgument = "--temporary-data"

    let dataDirectory: URL
    let defaults: UserDefaults
    /// `nil` on throwaway data.
    let installation: Installation?
    /// Whether this copy is new on data that was there before, so it looks once whether everything still works.
    var isNewCopy = false
    let general: GeneralSettings
    let loginItem: LoginItemModel
    let onboarding: OnboardingModel
    let island: IslandManager
    let droplets: DropletRegistry
    let shortcuts: ShortcutModel
    let appearance: AppearanceSettings
    let notices: NoticeSettings
    let integrations: Integrations
    let tools: Tools
    let navigation = Navigation()
    /// `nil` when the database could not be opened. Everything that does not store data still works.
    let storage: Storage?
    let problem: (any UserFacingError)?

    struct Integrations {
        let online: OnlineAccounts
        let calendar: CalendarDroplet
        let mail: MailDroplet
        let music: MusicDroplet
    }

    struct Tools {
        let timer: TimerDroplet
        let battery: BatteryDroplet
        let downloads: DownloadsDroplet
        let system: SystemDroplet
        let calculator: Calculator
        let cleaner: Cleaner
    }

    struct Storage {
        let database: AppDatabase
        let clipboard: ClipboardService
        let tray: TrayService
        let notes: NotesService
        let captureSettings: CaptureSettings
        let screenshots: ScreenshotFolder
        let recognition: RecognitionQueue
        /// What the clipboard page of the main window shows.
        let history: HistoryModel
    }

    @ObservationIgnored private lazy var windows = WindowPresenter { [weak self] in self?.releaseMemorySoon() }
    @ObservationIgnored private var powerSource: PowerSource?
    @ObservationIgnored private var isOnBattery = false
    @ObservationIgnored private var isUnattended = false
    @ObservationIgnored private var attendanceTask: Task<Void, Never>?
    @ObservationIgnored private var releaseTask: Task<Void, Never>?
    @ObservationIgnored private var pressureSource: (any DispatchSourceMemoryPressure)?
    @ObservationIgnored private var activity: SystemActivity?
    @ObservationIgnored private(set) lazy var palette = PaletteModel { [weak self] in self?.answers(to: $0) ?? [] }
    @ObservationIgnored private var clipboardPage: ClipboardDroplet?
    @ObservationIgnored private var areaCapture: AreaCapture?

    public init(
        dataDirectory: URL, defaults: UserDefaults, pasteboard: NSPasteboard, loginItem: any LoginItem,
        keyPoster: any KeyPoster = SystemKeyPoster(), installation: Installation? = nil
    ) {
        self.dataDirectory = dataDirectory
        self.defaults = defaults
        self.installation = installation
        general = GeneralSettings(defaults: defaults)
        self.loginItem = LoginItemModel(service: loginItem)
        onboarding = OnboardingModel(defaults: defaults)

        let appearance = AppearanceSettings(defaults: defaults)
        self.appearance = appearance

        Connections.migrate(defaults)
        let link = Link()
        let notices = NoticeSettings.migrated(in: defaults)
        self.notices = notices
        let online = OnlineAccounts(defaults: defaults)
        let integrations = Integrations(
            online: online,
            calendar: CalendarDroplet(defaults: defaults, online: online) {
                link.openMain(.calendar)
            } present: {
                link.island?.show($0)
            },
            mail: MailDroplet(defaults: defaults, online: online) { link.island?.show($0) },
            music: MusicDroplet(
                defaults: defaults, closeIsland: { link.island?.close() },
                openPermissions: { link.openPermissions() }
            ) { link.island?.show($0) })
        self.integrations = integrations
        let cleaner = Cleaner(defaults: defaults, present: { link.island?.show($0) })
        let quickClean = SystemTool(
            name: "Clean", detail: "Caches", button: QuickCleanButton(cleaner: cleaner),
            panel: QuickCleanPanel(cleaner: cleaner) {
                link.allowClean()
            } showFiles: {
                cleaner.leaveQuick()
                link.openMain(.cleaner)
            }, close: QuickCleanClose(cleaner: cleaner), isActive: { cleaner.isQuick })
        let power = BatteryMonitor()
        let tools = Tools(
            timer: TimerDroplet(defaults: defaults, takeScreenshot: { link.takeScreenshot() }) {
                link.notice(.timer, $0, "bell.fill", .orange, for: .seconds(8))
            },
            battery: BatteryDroplet(defaults: defaults, monitor: power) { link.notice(.battery, $0, $1, $2) },
            downloads: DownloadsDroplet(defaults: defaults) { link.island?.show($0) },
            system: SystemDroplet(defaults: defaults, power: power, tool: quickClean) {
                link.notice(.system, $0, $1, $2, for: .seconds(5))
            } open: {
                link.openMain(.system)
            }, calculator: Calculator(defaults: defaults, pasteboard: pasteboard),
            cleaner: cleaner)
        self.tools = tools
        let apps = AppsDroplet(defaults: defaults)
        var droplets: [any Droplet] = [
            CalculatorDroplet(calculator: tools.calculator),
            integrations.music,
            integrations.calendar,
            tools.system,
            tools.timer,
            tools.battery,
            ActionDroplet(
                // The id is from the button it replaced, so that it keeps the place the user gave it.
                id: "screenText", name: "Take Screenshot", symbol: "camera.viewfinder",
                summary: "A button that copies a picture of an area you select."
            ) { link.takeScreenshot() },
            AwakeDroplet(),
            apps,
            integrations.mail,
            tools.downloads,
        ]
        var storage: Storage?
        var problem: (any UserFacingError)?
        do {
            let database = try AppDatabase.open(in: dataDirectory)
            let clipboard = ClipboardService(
                store: try ClipStore(database: database), settings: ClipboardSettings(defaults: defaults),
                pasteboard: pasteboard, keyPoster: keyPoster)
            let captureSettings = CaptureSettings(defaults: defaults)
            let opened = Storage(
                database: database,
                clipboard: clipboard,
                tray: TrayService(
                    store: try TrayStore(database: database), pasteboard: pasteboard,
                    settings: TraySettings(defaults: defaults)),
                notes: NotesService(
                    store: NoteStore(database: database), settings: NotesSettings(defaults: defaults),
                    pasteboard: pasteboard),
                captureSettings: captureSettings,
                screenshots: ScreenshotFolder(clipboard: clipboard, settings: captureSettings),
                recognition: RecognitionQueue(clipboard: clipboard, settings: captureSettings),
                history: HistoryModel(service: clipboard))
            storage = opened
            let page = ClipboardDroplet(service: clipboard) {
                link.island?.close()
            } openHistory: {
                link.openMain(.clipboard)
            }
            clipboardPage = page
            droplets =
                [
                    page, TrayDroplet(service: opened.tray) { link.openMain(.tray) },
                    NotesDroplet(service: opened.notes),
                ] + droplets
        } catch {
            Log.app.error("Storage unavailable: \(String(describing: error), privacy: .private)")
            problem = error as? any UserFacingError ?? StorageError.cannotOpen(reason: error.localizedDescription)
        }
        self.storage = storage
        self.problem = problem
        self.droplets = DropletRegistry(droplets, defaults: defaults)
        shortcuts = ShortcutModel(defaults: defaults)
        let tray = storage?.tray
        let registry = self.droplets
        island = IslandManager(
            registry: self.droplets, settings: IslandSettings(defaults: defaults), notices: notices,
            appearance: appearance,
            openSettings: { link.openSettings() },
            drop: { pasteboard in
                // An app belongs with the other apps. Anything else goes to the tray.
                let urls = pasteboard.readObjects(
                    forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
                if registry.enabledIDs.contains(apps.info.id), apps.add(urls as? [URL] ?? []) {
                    link.island?.open(page: "home")
                    return true
                }
                return tray?.accept(pasteboard) ?? false
            })
        link.island = island
        if !registry.isArranged { island.arrange() }
        link.openSettings = { [weak self] in self?.openSettings() }
        link.openPermissions = { [weak self] in self?.openSettings(.permissions) }
        link.openMain = { [weak self] in self?.openMain($0) }
        link.allowClean = { [weak self] in self?.allowClean() }
        link.takeScreenshot = { [weak self] in self?.run(.screenshot) }
        connectNotices()
    }

    /// Breaks the circle between Droplets, which send notices, and the island, which shows the Droplets.
    private final class Link {
        weak var island: IslandManager?
        var openSettings: () -> Void = {}
        var openPermissions: () -> Void = {}
        var openMain: (MainView.Place) -> Void = { _ in }
        var takeScreenshot: () -> Void = {}
        var allowClean: () -> Void = {}

        func notice(
            _ kind: NoticeKind, _ title: String, _ symbol: String, _ tint: Color, for duration: Duration = .seconds(3)
        ) {
            island?.show(
                IslandNotice(kind: kind, duration: duration) {
                    AnyView(NoticeLabel(title, symbol: symbol, tint: tint))
                })
        }
    }

    public static func live(arguments: [String] = ProcessInfo.processInfo.arguments) -> AppContainer {
        guard arguments.contains(temporaryDataArgument) else {
            let directory = URL.applicationSupportDirectory.appending(path: "DynamicMac")
            let (installation, loginItem) = (Installation.current, SystemLoginItem())
            let origin = installation.origin(on: directory, .standard)
            if origin == .unknown, Installation.asksToStartFresh() {
                installation.erase(directory, .standard)
                if loginItem.status != .disabled { try? loginItem.setEnabled(false) }
            }
            installation.remember(in: .standard)
            let container = AppContainer(
                dataDirectory: directory, defaults: .standard, pasteboard: .general, loginItem: loginItem,
                installation: installation)
            container.isNewCopy = [.updated, .unknown].contains(origin) && container.onboarding.isFinished
            return container
        }
        let name = "DynamicMac.\(UUID().uuidString)"
        // A UI test passes the name of its own pasteboard after the argument.
        let pasteboard = arguments.last.flatMap { $0 == temporaryDataArgument ? nil : $0 } ?? name
        return AppContainer(
            dataDirectory: URL.temporaryDirectory.appending(path: name),
            defaults: UserDefaults(suiteName: name) ?? .standard, pasteboard: NSPasteboard(name: .init(pasteboard)),
            loginItem: SystemLoginItem())
    }

    // MARK: Running

    public func start() {
        appearance.apply()
        applyDockIcon()
        applyPower()
        NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.applyPower() } }
        watchPower()
        watchMemory()
        droplets.start()
        island.start()
        if let storage {
            storage.clipboard.refresh()
            storage.recognition.start()
            storage.screenshots.start()
            Task {
                await storage.clipboard.reload()
                await storage.tray.start()
                try? await storage.clipboard.store.removeUnusedFiles()
            }
        }
        activity = SystemActivity { [weak self] isAwake in
            self?.storage?.clipboard.setAwake(isAwake)
            self?.droplets.setAwake(isAwake)
            self?.island.setAwake(isAwake)
        }
        shortcuts.start { [weak self] in self?.run($0) }
        if installation != nil { Task { await integrations.online.removeOrphans() } }
        if isNewCopy { checkNewCopy() }
        // Someone who turned off every way in still needs one.
        let isReachable = general.showsMenuBarIcon || general.showsDockIcon || island.isVisible
        if !onboarding.isFinished {
            showOnboarding()
        } else if general.opensSettingsAtLaunch || !isReachable {
            openMain()
        }
        #if MEASURE
            Task { await Measurement(container: self).run() }
        #endif
    }

    /// Everything the user made stays: clips, files, favorite apps, accounts, connections and the folder with screenshots.
    func resetSettings() {
        general.reset()
        notices.reset()
        appearance.reset()
        appearance.apply()
        applyPower()
        shortcuts.reset()
        island.reset()
        tools.timer.settings.reset()
        tools.battery.settings.reset()
        tools.system.settings.reset()
        tools.downloads.settings.values = tools.downloads.settings.values.restored
        tools.calculator.resetSettings()
        tools.cleaner.settings.values = tools.cleaner.settings.values.restored
        integrations.calendar.settings.values = integrations.calendar.settings.values.restored
        integrations.mail.settings.values = integrations.mail.settings.values.restored
        integrations.music.settings.values = integrations.music.settings.values.restored
        guard let storage else { return }
        storage.clipboard.settings.values = storage.clipboard.settings.values.restored
        storage.notes.settings.reset()
        storage.captureSettings.recognizesText = true
        storage.captureSettings.language = nil
    }

    func run(_ command: AppCommand) {
        switch command {
        case .palette: searchCommands()
        case .window: openMain()
        case .newNote: writeNote()
        case .history: searchClipboard()
        case .island: island.toggle()
        case .screenshot: capture(.picture)
        case .screenText: capture(.text(language: storage?.captureSettings.language))
        case .pause:
            guard let clipboard = storage?.clipboard else { return }
            if clipboard.status == .paused { clipboard.resume() } else { clipboard.pause(for: nil) }
            let isPaused = clipboard.status == .paused
            notice(
                isPaused ? "Clipboard history paused" : "Clipboard history on", isPaused ? "pause.fill" : "play.fill")
        }
    }

    private func watchPower() {
        isOnBattery = PowerSource.isBattery
        powerSource = PowerSource { [weak self] in
            self?.isOnBattery = PowerSource.isBattery
            self?.applyPower()
        }
        attendanceTask = Task { [weak self] in
            while !Task.isCancelled {
                // Once nobody is there, a short look now and then notices when someone is back.
                let pause = self?.isUnattended == true ? 15.0 : 60
                try? await Task.sleep(for: .seconds(pause), tolerance: .seconds(pause / 4))
                guard let self else { return }
                let isUnattended = PowerSource.secondsWithoutInput > 120
                guard isUnattended != self.isUnattended else { continue }
                self.isUnattended = isUnattended
                applyPower()
            }
        }
        applyPower()
    }

    /// Pictures that nobody sees are read again when they are needed.
    private func watchMemory() {
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.releaseMemory() } }
        source.activate()
        pressureSource = source
    }

    /// A window that was closed is often opened again right away, so this waits a little.
    private func releaseMemorySoon() {
        releaseTask?.cancel()
        releaseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
            if !Task.isCancelled { self?.releaseMemory() }
        }
    }

    private func releaseMemory() {
        storage?.clipboard.releaseMemory()
        storage?.tray.releaseMemory()
        AppIcon.releaseMemory()
        // Gives pages that hold nothing any more back to macOS.
        malloc_zone_pressure_relief(nil, 0)
    }

    /// Everything that looks again and again, and everything that moves, follows low-power mode.
    func applyPower() {
        let isSaving =
            general.savesPower || general.followsLowPowerMode && ProcessInfo.processInfo.isLowPowerModeEnabled
        appearance.savesPower = isSaving
        let pace = Pace(isSaving: isSaving, isOnBattery: isOnBattery, isUnattended: isUnattended)
        droplets.setPace(pace)
        storage?.clipboard.pace = pace
    }

    /// Without the Dock icon the app also has no menus of its own.
    func applyDockIcon() {
        let policy = general.showsDockIcon ? NSApplication.ActivationPolicy.regular : .accessory
        if NSApp.activationPolicy() != policy { windows.setPolicy(policy) }
    }

    func openSettings(_ page: SettingsView.Page? = nil) { open(.settings(page ?? navigation.settingsPage)) }

    /// Without a route, the window opens where it was left.
    private func open(_ route: Navigation.Route? = nil) {
        if let route, route != navigation.route { navigation.route = route }
        palette.close()
        releaseTask?.cancel()
        windows.show { MainView(container: self).styled(by: appearance) }
    }

    /// Searches in the island, over the app in front, so that a clip can be pasted there. The window takes over where
    /// the island has no clipboard.
    private func searchClipboard() {
        guard let clipboardPage else { return }
        let id = clipboardPage.info.id
        guard island.isVisible, droplets.enabledIDs.contains(id) else { return openMain(.clipboard) }
        if island.isOpen(page: id) { return island.close() }
        clipboardPage.prepareSearch()
        island.open(page: id)
    }

    private func searchCommands() {
        if palette.isOpen, windows.isShowing { return palette.close() }
        // Without its tab in the island nothing has read the notes yet.
        Task { await storage?.notes.load() }
        openMain()
        palette.open(commands)
    }

    /// The island is closest. Where Notes is not part of it, the main window takes over.
    func writeNote() {
        storage?.notes.add()
        if droplets.enabledIDs.contains("notes") { island.open(page: "notes") } else { openMain(.notes) }
    }

    func writeNoteFromCopy() {
        guard let notes = storage?.notes else { return }
        guard notes.insertCopy(inNewNote: true) else {
            return notice("There is no copied text to save", "doc.on.clipboard")
        }
        openMain(.notes)
    }

    func openMain(_ place: MainView.Place? = nil) {
        island.close()
        open(place.map { .place($0) })
    }

    public func openMainWindow() { openMain() }

    func addEvent() {
        openMain(.calendar)
        let calendar = integrations.calendar
        if calendar.canWrite { calendar.addEvent() }
    }

    func showOnboarding() { open(.welcome) }

    /// The menu of the Dock icon.
    public func makeDockMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ActionItem.make("Open DynamicMac") { [weak self] in self?.openMain() })
        menu.addItem(ActionItem.make("Command Search") { [weak self] in self?.run(.palette) })
        if storage != nil { menu.addItem(ActionItem.make("Clipboard") { [weak self] in self?.openMain(.clipboard) }) }
        menu.addItem(ActionItem.make("Open Island") { [weak self] in self?.run(.island) })
        menu.addItem(ActionItem.make("Settings…") { [weak self] in self?.openSettings() })
        return menu
    }

    /// The app is about to quit, so nothing may wait any longer.
    public func finish() { storage?.notes.saveNow() }

    private func capture(_ purpose: AreaCapture.Purpose) {
        guard areaCapture == nil else { return }
        guard let clipboard = storage?.clipboard else {
            return notice("Could not open the clipboard history", "exclamationmark.circle")
        }
        let capture = AreaCapture(purpose) { [weak self] outcome in
            guard let self else { return }
            areaCapture = nil
            switch outcome {
            case .picture(let png):
                clipboard.copyPicture(png)
                notice("Screenshot copied", "camera.viewfinder")
            case .text(let text):
                clipboard.copyText(text)
                notice("Text copied", "text.viewfinder")
            case .nothingFound: notice("No text found there", "text.viewfinder")
            case .needsPermission:
                // The page says what to do, also when the switch in System Settings is on already.
                openSettings(.permissions)
                notice("macOS does not allow a screenshot yet", "lock.fill")
            case .failed: notice("Could not read the screen", "exclamationmark.circle")
            case .cancelled: break
            }
        }
        areaCapture = capture
        capture.start()
    }

    /// The panel of macOS would open behind the island.
    private func allowClean() {
        let wasOpen = island.isOpen(page: "home")
        island.close()
        NSApp.activate()
        tools.cleaner.allowQuick()
        if wasOpen { island.open(page: "home") }
    }

    private func notice(_ title: String, _ symbol: String) {
        island.show(
            IslandNotice(duration: .seconds(2), priority: .low) {
                AnyView(NoticeLabel(title, symbol: symbol, tint: .accentColor))
            })
    }

    private func connectNotices() {
        guard let clipboard = storage?.clipboard else { return }
        clipboard.onMessage = { [weak self] in self?.notice($0, $1) }
        clipboard.onSave = { [weak self] clip in
            self?.island.show(
                IslandNotice(
                    kind: clip.origin == .screenshot ? .screenshot : .copy,
                    duration: .seconds(clip.origin == .screenshot ? 4 : 2)
                ) {
                    AnyView(ClipNotice(clip: clip, service: clipboard))
                })
        }
    }
}

private final class ActionItem: NSObject {
    private let run: () -> Void

    private init(run: @escaping () -> Void) { self.run = run }

    static func make(_ title: String, run: @escaping () -> Void) -> NSMenuItem {
        let target = ActionItem(run: run)
        let item = NSMenuItem(title: title, action: #selector(choose), keyEquivalent: "")
        item.target = target
        // The menu item does not keep its target alive.
        item.representedObject = target
        return item
    }

    @objc private func choose() { run() }
}
