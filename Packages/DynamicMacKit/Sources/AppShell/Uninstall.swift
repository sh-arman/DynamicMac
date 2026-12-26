import AppKit
import BuiltInDroplets
import PersistenceKit

/// Where macOS keeps the installed app and what it stored outside the data folder. Throwaway data has none of this, so
/// a test can never remove the real app, its data or its login item.
public nonisolated struct Installation: Sendable {
    /// How this copy of the app came to the data it found.
    enum Origin { case fresh, same, updated, unknown }

    let app: URL
    let folders: [URL]
    var build = 0
    /// The number macOS gave the folder of the app. Another copy has another one, and `nil` means it is not known.
    var file: Int?

    /// Outside the sandbox these folders belong to every app, so there is nothing to empty.
    static var current: Installation {
        let isSandboxed = URL.homeDirectory.path().contains("/Library/Containers/")
        let library = ["Caches", "HTTPStorages", "Saved Application State", "WebKit"]
            .map { URL.libraryDirectory.appending(path: $0) }
        let app = Bundle.main.bundleURL
        let path = app.path(percentEncoded: false)
        return Installation(
            app: app, folders: isSandboxed ? library + [URL.temporaryDirectory] : [],
            build: (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap(Int.init) ?? 0,
            // macOS runs a download that nobody moved from a random place.
            file: path.contains("/AppTranslocation/")
                ? nil : (try? FileManager.default.attributesOfItem(atPath: path))?[.systemFileNumber] as? Int)
    }

    private static let key = "installedCopy"

    /// macOS keeps the data when somebody deletes the app in Finder and tells the next copy nothing. Homebrew updates
    /// the app in place, and a newer build in another place is an update by hand. The same or an older build that is not
    /// the copy of last time was most likely installed again.
    @MainActor func origin(on directory: URL, _ defaults: UserDefaults) -> Origin {
        let data = directory.appending(path: AppDatabase.fileName).path(percentEncoded: false)
        guard OnboardingModel(defaults: defaults).isFinished || FileManager.default.fileExists(atPath: data) else {
            return .fresh
        }
        guard let file else { return .same }
        let last = defaults.string(forKey: Self.key)?.split(separator: " ").compactMap { Int($0) } ?? []
        // Up to 1.1.2 nothing was remembered.
        guard last.count == 2 else { return .unknown }
        return last[1] == file ? .same : last[0] < build ? .updated : .unknown
    }

    func remember(in defaults: UserDefaults) {
        if let file { defaults.set("\(build) \(file)", forKey: Self.key) }
    }

    /// - Returns: Whether nothing is left.
    @discardableResult func erase(_ directory: URL, _ defaults: UserDefaults) -> Bool {
        Self.erase([directory], emptying: folders, defaults)
    }

    @discardableResult static func erase(_ items: [URL], emptying folders: [URL], _ defaults: UserDefaults) -> Bool {
        let files = FileManager.default
        let content = folders.flatMap {
            (try? files.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? []
        }
        for file in content + items { try? files.removeItem(at: file) }
        // Keys of macOS are listed too, but an app can only remove its own.
        for key in defaults.dictionaryRepresentation().keys { defaults.removeObject(forKey: key) }
        defaults.synchronize()
        return !items.contains { files.fileExists(atPath: $0.path(percentEncoded: false)) }
    }

    @MainActor static func asksToStartFresh() -> Bool {
        let alert = NSAlert()
        alert.messageText = "DynamicMac found your earlier data"
        alert.informativeText =
            "macOS keeps the data of an app that is deleted in Finder: here your settings, clipboard history, notes and connections.\n\nStart Fresh deletes them for good and connects nothing."
        alert.addButton(withTitle: "Continue with My Data")
        alert.addButton(withTitle: "Start Fresh").hasDestructiveAction = true
        NSApplication.shared.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }
}

extension AppContainer {
    /// Deletes everything DynamicMac saved, shows the app in Finder and quits. The sandbox does not let the app move
    /// itself to the Trash, and macOS tells an app nothing when somebody else does.
    func uninstall() async {
        if let installation {
            let leftovers = await clear()
            NSWorkspace.shared.activateFileViewerSelecting([installation.app])
            Self.tell(
                leftovers + [
                    Self.permissionNote, "To finish, press Quit and move DynamicMac to the Trash. Finder shows it.",
                ], isDone: leftovers.isEmpty, button: "Quit")
        }
        // Whatever still ran behind the message may have saved something again.
        erase()
        // An ordinary quit would save the notes and the windows once more.
        exit(0)
    }

    /// Deletes everything as well, and starts again like the first time.
    func resetEverything() async {
        if let installation {
            let leftovers = await clear()
            if !leftovers.isEmpty { Self.tell(leftovers, isDone: false, button: "Start Again") }
            erase()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            _ = try? await NSWorkspace.shared.openApplication(at: installation.app, configuration: configuration)
        } else {
            erase()
        }
        exit(0)
    }

    /// - Returns: What the user still has to do, in sentences.
    private func clear() async -> [String] {
        if loginItem.status != .disabled { loginItem.setEnabled(false) }
        var leftovers = await integrations.online.signOutOfAll()
        if !erase() {
            leftovers.append("Some data could not be deleted. Delete the folder of DynamicMac in Library, Containers.")
        }
        if loginItem.status != .disabled {
            leftovers.append("Remove DynamicMac in System Settings, under Login Items.")
        }
        return leftovers
    }

    /// - Returns: Whether nothing is left.
    @discardableResult func erase() -> Bool {
        Installation.erase([dataDirectory], emptying: installation?.folders ?? [], defaults)
    }

    static let permissionNote =
        "macOS keeps the permissions you gave, such as Calendars. You can turn them off in System Settings, under Privacy & Security."

    private static func tell(_ texts: [String], isDone: Bool, button: String) {
        let alert = NSAlert()
        alert.messageText = isDone ? "Your data is deleted" : "Almost everything is deleted"
        alert.informativeText = texts.joined(separator: "\n\n")
        alert.addButton(withTitle: button)
        NSApp.activate()
        alert.runModal()
    }
}

/// Up to 1.1.2 a permission of macOS was enough to connect an app.
enum Connections {
    /// Someone who already used DynamicMac keeps what was connected. New data starts with nothing.
    static func migrate(_ defaults: UserDefaults) {
        guard !defaults.bool(forKey: "connectionsChosen") else { return }
        defaults.set(true, forKey: "connectionsChosen")
        guard OnboardingModel(defaults: defaults).isFinished else { return }
        for (key, value) in Self.before where defaults.object(forKey: key) == nil { defaults.set(value, forKey: key) }
    }

    private static let before: [String: Any] = [
        "calendarUseMac": true, "mailUseApp": true, "mediaSources": ["music", "spotify", "safari", "chrome"],
    ]
}
