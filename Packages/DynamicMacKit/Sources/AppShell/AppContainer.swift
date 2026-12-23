import AppKit
import BuiltInDroplets
import CaptureKit
import ClipboardKit
import CoreKit
import DropletKit
import IslandKit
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
    let loginItem: LoginItemModel
    let onboarding: OnboardingModel
    let island: IslandManager
    let droplets: DropletRegistry
    let shortcuts: ShortcutModel
    /// `nil` when the database could not be opened. Everything that does not store data still works.
    let storage: Storage?
    let problem: (any UserFacingError)?

    struct Storage {
        let clipboard: ClipboardService
        let tray: TrayService
        let captureSettings: CaptureSettings
        let screenshots: ScreenshotFolder
        let recognition: RecognitionQueue
        let history: HistoryPanel
    }

    @ObservationIgnored private let windows = WindowPresenter()
    @ObservationIgnored private var activity: SystemActivity?
    @ObservationIgnored private var textCapture: ScreenTextCapture?

    public init(
        dataDirectory: URL, defaults: UserDefaults, pasteboard: NSPasteboard, loginItem: any LoginItem,
        keyPoster: any KeyPoster = SystemKeyPoster()
    ) {
        self.dataDirectory = dataDirectory
        self.loginItem = LoginItemModel(service: loginItem)
        onboarding = OnboardingModel(defaults: defaults)

        let link = Link()
        var droplets: [any Droplet] = [
            TimerDroplet { link.notice("Time is up", "bell.fill", .orange) },
            MusicDroplet(),
            CalendarDroplet(),
            BatteryDroplet { link.notice($0, $1, $2) },
            AwakeDroplet(),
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
                clipboard: clipboard, tray: TrayService(store: try TrayStore(database: database)),
                captureSettings: captureSettings,
                screenshots: ScreenshotFolder(clipboard: clipboard, settings: captureSettings),
                recognition: RecognitionQueue(clipboard: clipboard, settings: captureSettings),
                history: HistoryPanel(service: clipboard))
            storage = opened
            droplets.insert(
                contentsOf: [
                    ClipboardDroplet(service: clipboard) {
                        link.island?.close()
                        opened.history.show()
                    }, TrayDroplet(service: opened.tray),
                ], at: 0)
        } catch {
            Log.app.error("Storage unavailable: \(String(describing: error), privacy: .private)")
            problem = error as? any UserFacingError ?? StorageError.cannotOpen(reason: error.localizedDescription)
        }
        self.storage = storage
        self.problem = problem
        self.droplets = DropletRegistry(droplets, offByDefault: ["calendar", "music"], defaults: defaults)
        shortcuts = ShortcutModel(defaults: defaults)
        let tray = storage?.tray
        island = IslandManager(
            registry: self.droplets, settings: IslandSettings(defaults: defaults),
            openSettings: { link.openSettings() },
            drop: { tray?.accept($0) ?? false })
        link.island = island
        link.openSettings = { [weak self] in self?.openSettings() }
        connectNotices()
    }

    /// Breaks the circle between Droplets, which send notices, and the island, which shows the Droplets.
    private final class Link {
        weak var island: IslandManager?
        var openSettings: () -> Void = {}

        func notice(_ title: String, _ symbol: String, _ tint: Color) {
            island?.show(IslandNotice { AnyView(MessageNotice(title: title, symbol: symbol, tint: tint)) })
        }
    }

    public static func live(arguments: [String] = ProcessInfo.processInfo.arguments) -> AppContainer {
        guard arguments.contains(temporaryDataArgument) else {
            return AppContainer(
                dataDirectory: URL.applicationSupportDirectory.appending(path: "DynamicMac"), defaults: .standard,
                pasteboard: .general, loginItem: SystemLoginItem())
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
            activity = SystemActivity { storage.clipboard.setAwake($0) }
        }
        shortcuts.start { [weak self] in self?.run($0) }
        if !onboarding.isFinished { showOnboarding() }
    }

    func run(_ command: AppCommand) {
        switch command {
        case .history: storage?.history.toggle()
        case .island: island.toggle()
        case .screenText: captureScreenText()
        case .pause:
            guard let clipboard = storage?.clipboard else { return }
            if clipboard.status == .paused { clipboard.resume() } else { clipboard.pause(for: nil) }
            let isPaused = clipboard.status == .paused
            notice(
                isPaused ? "Clipboard history paused" : "Clipboard history on", isPaused ? "pause.fill" : "play.fill")
        }
    }

    func openSettings() {
        windows.show("Settings", size: CGSize(width: 780, height: 560)) { SettingsView(container: self) }
    }

    func showOnboarding() {
        windows.show("Welcome", size: CGSize(width: 560, height: 520)) {
            OnboardingView(container: self) { [weak self] in
                self?.onboarding.finish()
                self?.windows.close("Welcome")
            }
        }
    }

    private func captureScreenText() {
        guard textCapture == nil else { return }
        let capture = ScreenTextCapture { [weak self] outcome in
            guard let self else { return }
            textCapture = nil
            switch outcome {
            case .text(let text):
                storage?.clipboard.copyText(text)
                notice("Text copied", "text.viewfinder")
            case .nothingFound: notice("No text found there", "text.viewfinder")
            case .needsPermission: notice("Allow Screen Recording, then try again", "lock.fill")
            case .failed: notice("Could not read the screen", "exclamationmark.circle")
            case .cancelled: break
            }
        }
        textCapture = capture
        capture.start()
    }

    private func notice(_ title: String, _ symbol: String) {
        island.show(
            IslandNotice(duration: .seconds(2)) {
                AnyView(MessageNotice(title: title, symbol: symbol, tint: .accentColor))
            })
    }

    private func connectNotices() {
        guard let clipboard = storage?.clipboard else { return }
        clipboard.onMessage = { [weak self] in self?.notice($0, $1) }
        clipboard.onSave = { [weak self] clip in
            guard clipboard.settings.showsNotices else { return }
            self?.island.show(
                IslandNotice(duration: .seconds(2)) { AnyView(ClipNotice(clip: clip, service: clipboard)) })
        }
    }
}

private struct MessageNotice: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint)
        }
        .font(.headline)
        .accessibilityElement(children: .combine)
    }
}
