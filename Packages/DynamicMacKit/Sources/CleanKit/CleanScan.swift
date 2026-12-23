import Foundation

/// What the cleaner looks for. Each kind has its own folder, which the user allows.
public nonisolated enum CleanKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case caches, logs, downloads, large

    public var id: String { rawValue }
}

nonisolated struct CleanRules: Sendable {
    var logDays = 7
    var downloadDays = 90
    var largeMegabytes = 500
    /// Bundle identifiers and names of the apps that run, in lowercase. Their caches stay.
    var running: Set<String> = []
}

nonisolated struct CleanItem: Identifiable, Equatable, Sendable {
    /// The same name can hold another file later. These numbers tell.
    struct Identity: Equatable, Sendable {
        let device: Int32
        let number: UInt64
        let changed: Int
        let isFolder: Bool

        /// `nil` for a missing file and for a link, which this never follows.
        init?(of url: URL) {
            var info = stat()
            guard lstat(url.path(percentEncoded: false), &info) == 0 else { return nil }
            let type = info.st_mode & S_IFMT
            guard type == S_IFREG || type == S_IFDIR else { return nil }
            (device, number, changed) = (info.st_dev, info.st_ino, info.st_mtimespec.tv_sec)
            isFolder = type == S_IFDIR
        }
    }

    let url: URL
    let kind: CleanKind
    let size: Int64
    /// When it was last changed, or for a download opened or added, whichever is later.
    let date: Date
    /// Whether macOS or an app makes it again, or it can be downloaded again. Only these are selected at first.
    let isSuggested: Bool
    let identity: Identity

    var id: URL { url }
}

/// Finds and removes. It only ever reads inside the folder it is given, and only ever moves to the Trash.
nonisolated enum CleanScan {
    enum Refusal: Error, Equatable { case outside, changed, inUse }

    private static let installers: Set = ["dmg", "pkg", "mpkg", "xip", "iso"]
    private static let unfinished: Set = ["crdownload", "download", "part", "partial", "opdownload", "tmp"]
    /// Parts of macOS that do not carry its name.
    private static let system: Set = [
        "cloudkit", "familycircle", "geoservices", "metadata", "passkit", "gamekit", "askpermissiond", "homekit",
    ]
    private static let keys: Set<URLResourceKey> = [
        .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .contentModificationDateKey,
        .contentAccessDateKey, .addedToDirectoryDateKey, .totalFileAllocatedSizeKey, .isUbiquitousItemKey,
    ]

    /// Largest first. Too small ones are left out, so that the list stays readable.
    @concurrent static func items(
        of kind: CleanKind, in folder: URL, rules: CleanRules, now: Date = .now
    ) async throws -> [CleanItem] {
        // The error of the first look tells that the folder cannot be read.
        let children = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
        var items: [CleanItem] = []
        func add(_ url: URL, size: Int64, date: Date, isSuggested: Bool) {
            guard let identity = CleanItem.Identity(of: url) else { return }
            items.append(
                CleanItem(url: url, kind: kind, size: size, date: date, isSuggested: isSuggested, identity: identity))
        }
        let age = { (date: Date) in now.timeIntervalSince(date) / 86400 }
        switch kind {
        case .caches:
            for url in children where !isSystem(url) && !isInUse(url, running: rules.running) {
                let size = try size(of: url)
                if size >= 1_000_000 { add(url, size: size, date: changed(url), isSuggested: true) }
            }
        case .logs:
            try walk(folder) { url, values in
                guard values.isRegularFile == true, let date = values.contentModificationDate,
                    age(date) >= Double(rules.logDays)
                else { return true }
                add(url, size: Int64(values.totalFileAllocatedSize ?? 0), date: date, isSuggested: true)
                return true
            }
        case .downloads:
            for url in children where !unfinished.contains(url.pathExtension.lowercased()) {
                guard let values = try? url.resourceValues(forKeys: keys), values.isSymbolicLink != true,
                    values.isUbiquitousItem != true
                else { continue }
                let date =
                    [values.contentModificationDate, values.contentAccessDate, values.addedToDirectoryDate]
                    .compactMap { $0 }.max() ?? now
                let isInstaller = installers.contains(url.pathExtension.lowercased()) && values.isRegularFile == true
                guard age(date) >= (isInstaller ? 7 : Double(rules.downloadDays)) else { continue }
                add(url, size: try size(of: url), date: date, isSuggested: isInstaller)
            }
        case .large:
            try walk(folder) { url, values in
                // A home folder holds the data of all apps in its Library.
                if values.isDirectory == true { return url.lastPathComponent != "Library" }
                let size = Int64(values.totalFileAllocatedSize ?? 0)
                guard values.isRegularFile == true, values.isUbiquitousItem != true,
                    size >= Int64(rules.largeMegabytes) * 1_000_000
                else { return true }
                add(url, size: size, date: values.contentModificationDate ?? now, isSuggested: false)
                return true
            }
        }
        return items.sorted { ($1.size, $0.url.path) < ($0.size, $1.url.path) }
    }

    /// Moves one item to the Trash, if it is still what the user saw.
    @concurrent static func remove(
        _ item: CleanItem, from folder: URL, running: Set<String>, trash: @Sendable (URL) throws -> Void
    ) async throws {
        guard isInside(item.url, folder) else { throw Refusal.outside }
        guard CleanItem.Identity(of: item.url) == item.identity else { throw Refusal.changed }
        if item.kind == .caches, isSystem(item.url) || isInUse(item.url, running: running) { throw Refusal.inUse }
        try trash(item.url)
    }

    /// A folder on the way may have been replaced by a link to somewhere else.
    static func isInside(_ url: URL, _ folder: URL) -> Bool {
        let root = folder.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.pathComponents
        return ![".", "..", "/", ""].contains(url.lastPathComponent) && parent.starts(with: root)
    }

    static func isSystem(_ url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return name.hasPrefix("com.apple.") || system.contains(name)
    }

    /// A cache is named after the identifier of its app, a part of that, or the app itself.
    static func isInUse(_ url: URL, running: Set<String>) -> Bool {
        let name = url.lastPathComponent.lowercased()
        return running.contains { app in
            app == name || name.hasPrefix(app + ".") || app.hasPrefix(name + ".") || app.hasPrefix(name + " ")
                || app.split(separator: ".").contains(Substring(name))
        }
    }

    /// Whether the folder is one that this kind may look at. Nothing outside the home folder but other disks, and
    /// nothing where apps keep what they need.
    static func isAllowed(_ folder: URL, for kind: CleanKind, home: URL) -> Bool {
        let path = folder.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        let home = home.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        if let place = kind.fixedPlace { return path == home + place }
        if path.starts(with: home) {
            let rest = path.dropFirst(home.count)
            return rest.first.map { $0 != "Library" && !$0.hasPrefix(".") } ?? (kind == .large)
        }
        return path.count > 2 && path[1] == "Volumes"
    }

    private static func changed(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .now
    }

    private static func size(of url: URL) throws -> Int64 {
        var total: Int64 = 0
        let own = try? url.resourceValues(forKeys: keys)
        guard own?.isDirectory == true, own?.isSymbolicLink != true else {
            return Int64(own?.totalFileAllocatedSize ?? 0)
        }
        try walk(url, options: []) { _, values in
            total += Int64(values.totalFileAllocatedSize ?? 0)
            return true
        }
        return total
    }

    /// Links are never followed. `visit` returns whether to look inside a folder.
    private static func walk(
        _ folder: URL,
        options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles, .skipsPackageDescendants],
        visit: (URL, URLResourceValues) -> Bool
    ) throws {
        guard
            let files = FileManager.default.enumerator(
                at: folder, includingPropertiesForKeys: Array(keys), options: options, errorHandler: { _, _ in true })
        else { return }
        while let url = files.nextObject() as? URL {
            try Task.checkCancellation()
            guard let values = try? url.resourceValues(forKeys: keys), values.isSymbolicLink != true else { continue }
            if !visit(url, values) { files.skipDescendants() }
        }
    }
}

nonisolated extension CleanKind {
    /// Where macOS keeps it, inside the home folder. Such a kind looks nowhere else.
    var fixedPlace: [String]? {
        switch self {
        case .caches: ["Library", "Caches"]
        case .logs: ["Library", "Logs"]
        case .downloads, .large: nil
        }
    }
}
