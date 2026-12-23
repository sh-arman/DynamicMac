import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation

public nonisolated enum IslandStyle: String, CaseIterable, Sendable {
    /// From the notch where there is one, floating elsewhere.
    case automatic
    case floating
    case off
}

public typealias IslandSettings = PreferenceStore<IslandPreferences>

public nonisolated struct IslandPreferences: Preferences {
    public var opensOnHover = true
    public var showsInFullScreen = false
    public var usesSwipes = true
    /// The style of each display, by the key that survives unplugging.
    var styles: [String: String] = [:]

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case opensOnHover = "islandOpensOnHover"
        case showsInFullScreen = "islandShowsInFullScreen"
        case usesSwipes = "islandUsesSwipes"
        case styles = "islandStyles"
    }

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

    public private(set) var displays: [DisplayInfo] = []
    public let settings: IslandSettings

    @ObservationIgnored private let registry: DropletRegistry
    @ObservationIgnored private let appearance: AppearanceSettings
    @ObservationIgnored private let openSettings: () -> Void
    @ObservationIgnored private let drop: (NSPasteboard) -> Bool
    @ObservationIgnored private let notices = NoticeCenter()
    @ObservationIgnored private var controllers: [UInt32: IslandController] = [:]
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var dragMonitor: Any?
    @ObservationIgnored private var lastDragCount = 0
    @ObservationIgnored private var isRunning = false

    public init(
        registry: DropletRegistry, settings: IslandSettings, appearance: AppearanceSettings,
        openSettings: @escaping () -> Void, drop: @escaping (NSPasteboard) -> Bool
    ) {
        self.registry = registry
        self.settings = settings
        self.appearance = appearance
        self.openSettings = openSettings
        self.drop = drop
        notices.showsOnlyUrgent = { [weak self] in
            guard let controllers = self?.controllers.values, !controllers.isEmpty else { return false }
            return controllers.allSatisfy(\.machine.isOpen)
        }
        notices.isInUse = { [weak self] in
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
    }

    public func stop() {
        isRunning = false
        NotificationCenter.default.removeObserver(self)
        refreshTask?.cancel()
        if let dragMonitor { NSEvent.removeMonitor(dragMonitor) }
        dragMonitor = nil
        for controller in controllers.values { controller.tearDown() }
        controllers = [:]
        notices.stop()
    }

    public func show(_ notice: IslandNotice) { notices.post(notice) }

    /// Displays may have changed while they slept.
    public func setAwake(_ isAwake: Bool) {
        notices.isAwake = isAwake
        if isAwake, isRunning { displaysChanged() }
    }

    /// Opens on the display the user is looking at.
    public func open(page id: String?) {
        current?.open(page: id)
    }

    public func close() {
        for controller in controllers.values { controller.close() }
    }

    public func toggle() {
        guard let current else { return }
        if current.machine.isOpen { current.close() } else { current.open(page: nil) }
    }

    /// Opens Home with the editor, where Droplets can be dragged in, out and around.
    public func edit() {
        current?.edit()
    }

    /// Call after changing a setting that affects the window.
    public func settingsChanged() {
        guard isRunning else { return }
        for controller in controllers.values { controller.applySettings() }
        refresh()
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
                display: display, prefersPill: settings.values.style(for: display.key) == .floating)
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
        let pasteboard = NSPasteboard(name: .drag)
        if ended {
            lastDragCount = pasteboard.changeCount
            // A drop on the island arrives after this event, so give it time to win.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                for controller in self?.controllers.values.map({ $0 }) ?? [] { controller.dragEnded(dropped: false) }
            }
            return
        }
        guard pasteboard.changeCount != lastDragCount else { return }
        let mouse = NSEvent.mouseLocation
        for controller in controllers.values {
            if controller.machine.state == .dragging {
                controller.dragMoved(to: mouse)
                continue
            }
            guard controller.layout.dragZone.contains(mouse), pasteboard.types?.contains(.fileURL) == true else {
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
