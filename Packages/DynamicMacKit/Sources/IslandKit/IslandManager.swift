import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI

public nonisolated enum IslandStyle: String, CaseIterable, Sendable {
    /// From the notch where there is one, floating elsewhere.
    case automatic
    case floating
    case off
}

public typealias IslandSettings = PreferenceStore<IslandPreferences>

public nonisolated struct IslandPreferences: Preferences {
    public var opensOnHover = true
    /// Seconds until it opens under the pointer, and until it closes behind it.
    public var openDelay = 0.14
    public var closeDelay = 0.4
    public var showsInFullScreen = false
    public var usesSwipes = true
    /// Whether a file near the island opens the tray.
    public var opensForFiles = true
    /// How fast it opens and closes, compared to the original.
    public var speed = 1.0
    /// How many activities the closed island shows.
    public var activityCount = 2
    public var width = IslandMetrics().width
    public var rows = IslandMetrics().rows
    public var offset = IslandMetrics().offset
    public var alignment = IslandAlignment.center
    /// Between the cards.
    public var spacing = 10.0
    public var corners = 1.0
    public var savedPresets: [IslandPreset] = []
    /// The user's own arrangement, kept while a preset is in use.
    public var ownPreset: IslandPreset?
    /// The style of each display, by the key that survives unplugging.
    var styles: [String: String] = [:]

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case opensOnHover = "islandOpensOnHover"
        case openDelay = "islandOpenDelay"
        case closeDelay = "islandCloseDelay"
        case speed = "islandSpeed"
        case activityCount = "islandActivityCount"
        case width = "islandWidth"
        case rows = "islandRows"
        case offset = "islandOffset"
        case alignment = "islandAlignment"
        case spacing = "islandSpacing"
        case corners = "islandCorners"
        case savedPresets = "islandPresets"
        case ownPreset = "islandOwnPreset"
        case showsInFullScreen = "islandShowsInFullScreen"
        case opensForFiles = "islandOpensForFiles"
        case usesSwipes = "islandUsesSwipes"
        case styles = "islandStyles"
    }

    var metrics: IslandMetrics { IslandMetrics(width: width, rows: rows, offset: offset, alignment: alignment) }

    public func style(for displayKey: String) -> IslandStyle {
        styles[displayKey].flatMap(IslandStyle.init) ?? .automatic
    }

    public mutating func setStyle(_ style: IslandStyle, for displayKey: String) {
        styles[displayKey] = style.rawValue
    }
}

/// Keeps one island on every display that wants one.
@Observable
public final class IslandManager: IslandPresenting {
    public struct DisplayInfo: Identifiable, Equatable {
        public let id: String
        public let name: String
        public let hasNotch: Bool
    }

    /// Whether any display has an island.
    public var isVisible: Bool { !controllers.isEmpty }
    public private(set) var displays: [DisplayInfo] = []
    public let settings: IslandSettings

    @ObservationIgnored let registry: DropletRegistry
    @ObservationIgnored private let appearance: AppearanceSettings
    @ObservationIgnored private let openSettings: () -> Void
    @ObservationIgnored private let drop: (NSPasteboard) -> Bool
    @ObservationIgnored private let notices: NoticeCenter
    @ObservationIgnored private var controllers: [UInt32: IslandController] = [:]
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var dragMonitor: Any?
    @ObservationIgnored private var lastDragCount = 0
    @ObservationIgnored private var isRunning = false

    public init(
        registry: DropletRegistry, settings: IslandSettings, notices: NoticeSettings,
        appearance: AppearanceSettings, openSettings: @escaping () -> Void, drop: @escaping (NSPasteboard) -> Bool
    ) {
        self.registry = registry
        self.settings = settings
        self.notices = NoticeCenter(settings: notices)
        self.appearance = appearance
        self.openSettings = openSettings
        self.drop = drop
        self.notices.showsOnlyUrgent = { [weak self] in
            guard let controllers = self?.controllers.values, !controllers.isEmpty else { return false }
            return controllers.allSatisfy(\.machine.isOpen)
        }
        self.notices.isInUse = { [weak self] in
            self?.controllers.values.contains { $0.machine.phase == .notice && $0.machine.isPointerInside } ?? false
        }
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        MenuTracker.start()
        watchDrags()
        refresh()
        observeSettings()
    }

    public func stop() {
        isRunning = false
        NotificationCenter.default.removeObserver(self)
        for task in [refreshTask, previewTask] { task?.cancel() }
        previewTask = nil
        if let dragMonitor { NSEvent.removeMonitor(dragMonitor) }
        dragMonitor = nil
        for controller in controllers.values { controller.tearDown() }
        controllers = [:]
        notices.stop()
    }

    public func show(_ notice: IslandNotice) { notices.post(notice) }

    /// Looks and sounds like any other, for the settings.
    public func showExample() {
        let settings = notices.settings
        NSSound(named: settings.sound)?.play()
        show(
            IslandNotice(duration: .seconds(3) * settings.length.factor, priority: .urgent) {
                AnyView(NoticeLabel("This is a notice", symbol: "bell.fill", tint: .orange))
            })
    }

    /// Displays may have changed while they slept.
    public func setAwake(_ isAwake: Bool) {
        notices.isAwake = isAwake
        if isAwake, isRunning { displaysChanged() }
    }

    /// Opens on the display the user is looking at.
    public func open(page id: String?) {
        current?.open(page: id)
    }

    /// Shows a change for a moment, or as long as the pointer is on it. The island stays if it was open already.
    public func preview() {
        guard let controller = current, !controller.machine.isOpen || previewTask != nil else { return }
        controller.open(page: nil)
        previewTask?.cancel()
        previewTask = Task { [weak self, weak controller] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.previewTask = nil
            controller?.release()
        }
    }

    public func close() {
        for controller in controllers.values { controller.close() }
    }

    /// Whether it is open on this page.
    public func isOpen(page id: String) -> Bool {
        current.map { $0.machine.isOpen && $0.page == id } ?? false
    }

    public func toggle() {
        guard let current else { return }
        if current.machine.isOpen { current.close() } else { current.open(page: nil) }
    }

    /// Opens Home with the editor, where Droplets can be dragged in, out and around.
    public func edit() {
        current?.edit()
    }

    /// Follows its own settings by itself. Call this after a change in the appearance that affects the window.
    public func settingsChanged() {
        guard isRunning else { return }
        refresh()
        for controller in controllers.values { controller.settingsChanged() }
    }

    private func observeSettings() {
        withObservationTracking {
            _ = settings.values
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.isRunning else { return }
                self.observeSettings()
                self.settingsChanged()
            }
        }
    }

    private var current: IslandController? {
        let mouse = NSEvent.mouseLocation
        return controllers.values.first { $0.layout.display.frame.insetBy(dx: -1, dy: -1).contains(mouse) }
            ?? NSScreen.main.flatMap { controllers[$0.displayID] } ?? controllers.values.first
    }

    // MARK: Displays

    @objc private func displaysChanged() {
        // macOS sends several of these for one change.
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private func refresh() {
        let current = NSScreen.screens.map(\.islandDisplay)
        displays = current.map { DisplayInfo(id: $0.key, name: $0.name, hasNotch: $0.notch != nil) }

        var wanted: [UInt32: IslandLayout] = [:]
        for display in current where settings.values.style(for: display.key) != .off {
            wanted[display.id] = IslandLayout(
                display: display, prefersPill: settings.values.style(for: display.key) == .floating,
                metrics: settings.values.metrics)
        }
        for (id, controller) in controllers {
            if let layout = wanted[id] {
                controller.place(layout)
            } else {
                controller.tearDown()
                controllers[id] = nil
            }
        }
        for (id, layout) in wanted where controllers[id] == nil {
            let controller = IslandController(
                layout: layout, registry: registry, settings: settings, appearance: appearance,
                notices: notices, openSettings: openSettings, drop: drop)
            controllers[id] = controller
            controller.show()
        }
    }

    // MARK: Drags

    /// Opens the tray as a file comes near, so the user has a large target.
    private func watchDrags() {
        lastDragCount = NSPasteboard(name: .drag).changeCount
        dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) {
            [weak self] event in
            let isUp = event.type == .leftMouseUp
            MainActor.assumeIsolated { self?.dragMoved(ended: isUp) }
        }
    }

    private func dragMoved(ended: Bool) {
        // Every drag of every app comes through here, so the first question is the cheap one.
        let mouse = NSEvent.mouseLocation
        let isDragging = controllers.values.contains { $0.machine.state == .dragging }
        guard ended || isDragging || controllers.values.contains(where: { $0.layout.dragZone.contains(mouse) }) else {
            return
        }
        let pasteboard = NSPasteboard(name: .drag)
        if ended {
            lastDragCount = pasteboard.changeCount
            guard isDragging else { return }
            // A drop on the island arrives after this event, so give it time to win.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                for controller in self?.controllers.values.map({ $0 }) ?? [] { controller.dragEnded(dropped: false) }
            }
            return
        }
        guard pasteboard.changeCount != lastDragCount else { return }
        for controller in controllers.values {
            if controller.machine.state == .dragging {
                controller.dragMoved(to: mouse)
                continue
            }
            guard settings.opensForFiles, controller.layout.dragZone.contains(mouse),
                pasteboard.types?.contains(.fileURL) == true
            else {
                continue
            }
            controller.dragApproached()
        }
    }
}

extension NSScreen {
    fileprivate var displayID: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    fileprivate var islandDisplay: Display {
        let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue()
        let key = uuid.map { CFUUIDCreateString(nil, $0) as String } ?? localizedName
        return Display(
            id: displayID, key: key, name: localizedName, frame: frame,
            menuBarHeight: max(frame.maxY - visibleFrame.maxY, NSStatusBar.system.thickness),
            notch: Display.notch(
                in: frame, safeTop: safeAreaInsets.top, left: auxiliaryTopLeftArea, right: auxiliaryTopRightArea))
    }
}
