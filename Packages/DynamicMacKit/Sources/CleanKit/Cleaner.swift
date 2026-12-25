import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import PlatformKit
import SwiftUI

public typealias CleanSettings = PreferenceStore<CleanPreferences>

public nonisolated struct CleanPreferences: Preferences {
    /// What was done, without any name.
    struct Record: Codable, Equatable {
        let date: Date
        let count: Int
        let size: Int64
        let failures: Int
    }

    /// Bookmarks of the folders the user allowed.
    var folders: [String: Data] = [:]
    var logDays = 7
    var downloadDays = 90
    var largeMegabytes = 500
    var log: [Record] = []

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case folders = "cleanFolders"
        case logDays = "cleanLogDays"
        case downloadDays = "cleanDownloadDays"
        case largeMegabytes = "cleanLargeMegabytes"
        case log = "cleanLog"
    }

    /// The folders and the log stay.
    public var restored: Self {
        var result = Self()
        (result.folders, result.log) = (folders, log)
        return result
    }
}

/// Looks for files nobody needs in the folders the user allowed, and moves those the user confirms to the Trash.
@Observable
public final class Cleaner {
    enum Phase: Equatable {
        case start, scanning, review
        case cleaning(done: Int, of: Int)
        case finished
    }

    struct Failure: Identifiable {
        let name: String
        let reason: String
        let id = UUID()
    }

    struct Space {
        let available: Int64
        let total: Int64
    }

    public let settings: CleanSettings
    private(set) var phase = Phase.start
    /// Nothing has been looked for yet, so the page itself still lists the folders.
    public var isAtStart: Bool { phase == .start }
    private(set) var items: [CleanItem] = []
    /// The kinds whose folder could not be read.
    private(set) var unreadable: Set<CleanKind> = []
    private(set) var failures: [Failure] = []
    private(set) var removed: (count: Int, size: Int64) = (0, 0)
    private(set) var space: Space?
    var selection: Set<URL> = []
    /// Whether a card shows this clean from start to end, without the page.
    public private(set) var isQuick = false
    private(set) var quickProblem: String?
    @ObservationIgnored var isQuickVisible = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let home: URL
    @ObservationIgnored private let trash: @Sendable (URL) throws -> Void
    @ObservationIgnored private let present: (IslandNotice) -> Void

    /// - Parameter trash: Replaced in tests, which never use the real Trash.
    public init(
        defaults: UserDefaults, present: @escaping (IslandNotice) -> Void = { _ in }, home: URL = .realHome,
        trash: @escaping @Sendable (URL) throws -> Void = {
            try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
        }
    ) {
        settings = CleanSettings(defaults: defaults)
        self.home = home
        self.trash = trash
        self.present = present
    }

    var isBusy: Bool { task != nil }
    var allowed: [CleanKind] { CleanKind.allCases.filter { settings.folders[$0.rawValue] != nil } }
    var selected: [CleanItem] { items.filter { selection.contains($0.url) } }
    var lastCleaning: CleanPreferences.Record? { settings.log.first }

    // MARK: Folders

    func suggestedFolder(for kind: CleanKind) -> URL {
        switch kind {
        case .caches, .logs: home.appending(path: kind.fixedPlace?.joined(separator: "/") ?? "")
        case .downloads: home.appending(path: "Downloads")
        case .large: home
        }
    }

    /// Asks for the folder. macOS gives the app access to this one folder only.
    /// - Returns: What is wrong with the folder, or `nil`.
    func choose(_ kind: CleanKind) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = suggestedFolder(for: kind)
        panel.prompt = "Allow"
        panel.message =
            kind.fixedPlace == nil
            ? "Choose the folder to look in for \(kind.title.lowercased())."
            : "This is the folder with \(kind.title.lowercased()). Press Allow without choosing another one."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return allow(url, for: kind)
    }

    func allow(_ url: URL, for kind: CleanKind) -> String? {
        guard CleanScan.isAllowed(url, for: kind, home: home) else {
            return kind.fixedPlace == nil
                ? "DynamicMac does not clean there. Choose a folder with your own files."
                : "That is another folder. Press Allow without choosing one."
        }
        guard let bookmark = try? FileBookmark.create(for: url, isReadOnly: false) else {
            return "macOS did not allow this folder."
        }
        settings.folders[kind.rawValue] = bookmark
        forget(kind)
        return nil
    }

    func disallow(_ kind: CleanKind) {
        settings.folders[kind.rawValue] = nil
        forget(kind)
    }

    func folderName(of kind: CleanKind) -> String? {
        settings.folders[kind.rawValue].flatMap(FileBookmark.resolve)?.url.lastPathComponent
    }

    private func forget(_ kind: CleanKind) {
        items.removeAll { $0.kind == kind }
        selection.formIntersection(items.map(\.url))
        unreadable.remove(kind)
    }

    // MARK: Scan and clean

    /// Apps make caches again, and nobody misses old logs. A quick clean leaves the user's own files alone.
    private static let quickKinds: [CleanKind] = [.caches, .logs]

    var needsQuickFolder: Bool {
        let folders = allowed.filter(Self.quickKinds.contains)
        guard !folders.isEmpty else { return true }
        // Without the caches, most of what could be cleaned stays unseen.
        return phase == .review && items.isEmpty && (unreadable.isSuperset(of: folders) || !folders.contains(.caches))
    }

    /// "app caches and old logs", as far as they are allowed.
    var quickNames: String {
        allowed.filter(Self.quickKinds.contains).map { $0.title.lowercased() }.formatted(.list(type: .and))
    }

    public func beginQuick() {
        guard task == nil else { return }
        scan(Self.quickKinds)
        isQuick = true
    }

    public func endQuick() {
        cancel()
        (isQuick, quickProblem) = (false, nil)
        if task == nil { (phase, items, selection) = (.start, [], []) }
    }

    /// The page goes on with what the card found.
    public func leaveQuick() { isQuick = false }

    public func allowQuick() {
        quickProblem = choose(.caches)
        beginQuick()
    }

    func scan(_ kinds: [CleanKind] = CleanKind.allCases) {
        guard task == nil else { return }
        isQuick = false
        let allowed = allowed.filter(kinds.contains)
        (phase, items, selection, failures, unreadable) = (.scanning, [], [], [], [])
        let rules = CleanRules(
            logDays: max(settings.logDays, 1), downloadDays: max(settings.downloadDays, 7),
            largeMegabytes: max(settings.largeMegabytes, 50), running: Self.runningApps())
        let start = ContinuousClock.now
        task = Task {
            for kind in allowed {
                guard let folder = settings.folders[kind.rawValue].flatMap(FileBookmark.resolve),
                    CleanScan.isAllowed(folder.url, for: kind, home: home)
                else {
                    unreadable.insert(kind)
                    continue
                }
                do {
                    let found = try await CleanScan.items(of: kind, in: folder.url, rules: rules)
                    // One file can be both an old download and a large file.
                    let known = Set(items.map(\.url.standardizedFileURL))
                    items += found.filter { !known.contains($0.url.standardizedFileURL) }
                } catch is CancellationError {
                    break
                } catch {
                    unreadable.insert(kind)
                }
            }
            if Task.isCancelled { items = [] }
            selection = Set(items.filter(\.isSuggested).map(\.url))
            // The card does not show the space, and macOS can take seconds to work it out.
            if !isQuick { await readSpace() }
            // In the card, a ring that only flashes would look like a mistake.
            if isQuick, !allowed.isEmpty { try? await Task.sleep(until: start + .milliseconds(900)) }
            if Task.isCancelled { (items, selection) = ([], []) }
            phase = Task.isCancelled ? .start : .review
            task = nil
            // One press does it all. What goes is only what apps make again, and it stays in the Trash.
            if isQuick { clean() }
        }
    }

    /// Moves what is selected to the Trash. The page asks before, and the button of the card is for this alone.
    func clean() {
        guard task == nil, phase == .review, !selected.isEmpty else { return }
        let chosen = selected
        (failures, removed) = ([], (0, 0))
        phase = .cleaning(done: 0, of: chosen.count)
        task = Task {
            var folders: [CleanKind: ScopedFile] = [:]
            for kind in Set(chosen.map(\.kind)) {
                folders[kind] = settings.folders[kind.rawValue].flatMap(FileBookmark.resolve)
            }
            for (index, item) in chosen.enumerated() {
                if Task.isCancelled { break }
                do {
                    guard let folder = folders[item.kind] else { throw CleanScan.Refusal.outside }
                    try await CleanScan.remove(item, from: folder.url, running: Self.runningApps(), trash: trash)
                    removed = (removed.count + 1, removed.size + item.size)
                    items.removeAll { $0.url == item.url }
                } catch {
                    failures.append(Failure(name: item.url.lastPathComponent, reason: Self.reason(error)))
                }
                phase = .cleaning(done: index + 1, of: chosen.count)
            }
            selection = []
            if removed.count + failures.count > 0 {
                let record = CleanPreferences.Record(
                    date: .now, count: removed.count, size: removed.size, failures: failures.count)
                settings.log = Array(([record] + settings.log).prefix(30))
            }
            if !isQuick { await readSpace() }
            phase = .finished
            task = nil
            guard !(isQuick && isQuickVisible) else { return }
            let text = Self.summary(removed.count, removed.size)
            present(
                IslandNotice(duration: .seconds(5)) {
                    AnyView(Label(text, systemImage: "trash.fill").font(.headline).lineLimit(2))
                })
        }
    }

    func cancel() { task?.cancel() }

    func readSpace() async {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        let home = home
        // Off the main thread, because macOS first works out what it could clear.
        let (total, available) = await Task.detached {
            let values = try? home.resourceValues(forKeys: keys)
            return (values?.volumeTotalCapacity, values?.volumeAvailableCapacityForImportantUsage)
        }.value
        guard let total, total > 0, let available else { return }
        space = Space(available: min(max(available, 0), Int64(total)), total: Int64(total))
    }

    static func summary(_ count: Int, _ size: Int64) -> String {
        "\(count) \(count == 1 ? "item" : "items"), \(size.formatted(.byteCount(style: .file))), moved to the Trash"
    }

    private static func runningApps() -> Set<String> {
        Set(
            NSWorkspace.shared.runningApplications.flatMap { [$0.bundleIdentifier, $0.localizedName] }
                .compactMap { $0?.lowercased() }.filter { !$0.isEmpty })
    }

    private static func reason(_ error: any Error) -> String {
        switch error as? CleanScan.Refusal {
        case .outside: "It is no longer in the folder you allowed."
        case .changed: "It changed after the scan, so it was left alone."
        case .inUse: "Its app is open."
        case nil: error.localizedDescription
        }
    }
}

extension CleanKind {
    var title: String {
        switch self {
        case .caches: "App caches"
        case .logs: "Old logs"
        case .downloads: "Old downloads"
        case .large: "Large files"
        }
    }

    var symbol: String {
        switch self {
        case .caches: "shippingbox.fill"
        case .logs: "doc.text.fill"
        case .downloads: "arrow.down.circle.fill"
        case .large: "externaldrive.fill"
        }
    }

    var color: Color {
        switch self {
        case .caches: .orange
        case .logs: .gray
        case .downloads: .blue
        case .large: .purple
        }
    }

    var explanation: String {
        switch self {
        case .caches: "Apps make these again when they need them. Those of macOS and of open apps are left out."
        case .logs: "Reports of apps about what they did."
        case .downloads: "Installers after a week, and other files nobody opened for a long time."
        case .large: "The largest files in a folder you choose."
        }
    }
}
