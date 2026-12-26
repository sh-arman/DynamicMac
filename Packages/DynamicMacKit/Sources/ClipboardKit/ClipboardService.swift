import AppKit
import CoreKit
import Observation
import PersistenceKit
import PlatformKit

/// Watches the clipboard and owns every change to the history. Views read from here and never keep their own copy.
@Observable
public final class ClipboardService {
    public enum Status: Equatable {
        case off
        case watching
        case paused
        /// macOS is set to ask or refuse when an app reads the clipboard on its own.
        case blocked
    }

    public private(set) var status = Status.off
    public private(set) var recent: [Clip] = []
    public private(set) var categories: [ClipCategory] = []
    public private(set) var sources: [SourceApp] = []
    /// Grows with every change to the history, so views know when to load again.
    public private(set) var revision = 0
    public private(set) var problem: String?
    /// The clip that was copied a moment ago, so that its place in the list can say so.
    private(set) var copiedID: Int64?
    @ObservationIgnored private var copiedTask: Task<Void, Never>?

    public let settings: ClipboardSettings
    public let store: ClipStore
    @ObservationIgnored public var onSave: (Clip) -> Void = { _ in }
    @ObservationIgnored public var onMessage: (_ text: String, _ symbol: String) -> Void = { _, _ in }

    @ObservationIgnored let keyPoster: any KeyPoster
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var lastCount = 0
    @ObservationIgnored private var lastPurge = Date.distantPast
    @ObservationIgnored private var frontAppObserver: (any NSObjectProtocol)?
    /// The bundle identifier of the app in front.
    @ObservationIgnored private var frontApp: String?
    /// Every app that was in front since the last check.
    @ObservationIgnored private var recentApps: Set<String> = []
    @ObservationIgnored private var isAwake = true
    @ObservationIgnored private var denialCount = 0
    /// Discards work that was started before the history was erased.
    @ObservationIgnored private var eraseCount = 0
    @ObservationIgnored private let thumbnails = NSCache<NSString, NSImage>()

    public init(store: ClipStore, settings: ClipboardSettings, pasteboard: NSPasteboard, keyPoster: any KeyPoster) {
        self.store = store
        self.settings = settings
        self.pasteboard = pasteboard
        self.keyPoster = keyPoster
        // One drawn picture takes up to 1.6 MB, however small its file is.
        thumbnails.totalCostLimit = 12 << 20
    }

    // MARK: Watching

    /// Call at launch and whenever a setting that affects watching changes.
    public func refresh() {
        pollTask?.cancel()
        pollTask = nil
        if let until = settings.pausedUntil, until <= .now { settings.pausedUntil = nil }
        status =
            !settings.isEnabled ? .off : settings.pausedUntil != nil ? .paused : isAccessBlocked ? .blocked : .watching
        guard isAwake, status == .watching || (status == .paused && settings.pausedUntil != .distantFuture) else {
            return
        }
        // Whatever was copied while this app was not watching stays unsaved.
        lastCount = pasteboard.changeCount
        denialCount = 0
        frontApp = Self.frontmostApp?.bundleID
        recentApps = Set([frontApp].compactMap(\.self))
        watchFrontApp()
        pollTask = Task { [weak self] in
            while !Task.isCancelled, let interval = self?.poll() {
                // The room lets macOS wake up once for several things.
                try? await Task.sleep(for: interval, tolerance: interval / 4)
            }
        }
    }

    /// macOS says when another app comes to the front, so the checks need not ask for it.
    private func watchFrontApp() {
        guard frontAppObserver == nil else { return }
        frontAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.frontApp = Self.frontmostApp?.bundleID
                if let id = self?.frontApp { self?.recentApps.insert(id) }
            }
        }
    }

    /// Looks at the clipboard less often. A copy then takes a moment longer to appear.
    @ObservationIgnored public var pace = Pace.full

    public func setAwake(_ isAwake: Bool) {
        guard isAwake != self.isAwake else { return }
        self.isAwake = isAwake
        refresh()
    }

    /// Pass `nil` to pause until the user resumes.
    public func pause(for seconds: TimeInterval?) {
        settings.pausedUntil = seconds.map { Date.now.addingTimeInterval($0) } ?? .distantFuture
        refresh()
    }

    public func resume() {
        settings.pausedUntil = nil
        refresh()
    }

    /// The user asked for this copy, so it also works while watching is paused or blocked.
    public func saveNow() {
        capture(from: Self.frontmostApp, isManual: true)
    }

    private var isAccessBlocked: Bool {
        guard #available(macOS 15.4, *) else { return false }
        return pasteboard.accessBehavior == .ask || pasteboard.accessBehavior == .alwaysDeny
    }

    /// Returns the time until the next check, or `nil` to stop.
    private func poll() -> Duration? {
        if status == .paused {
            guard let until = settings.pausedUntil, until > .now else {
                refresh()
                return nil
            }
            return .seconds(min(max(until.timeIntervalSinceNow, 0.1), 5))
        }
        guard status == .watching else { return nil }
        if Date.now.timeIntervalSince(lastPurge) > 3600 { purge() }
        let count = pasteboard.changeCount
        if count != lastCount {
            lastCount = count
            let app = Self.frontmostApp
            if let app { recentApps.insert(app.bundleID) }
            // The user may have switched apps since the copy, so an ignored app in between counts too.
            if recentApps.isDisjoint(with: settings.ignoredApps) { capture(from: app, isManual: false) }
            frontApp = app?.bundleID
        }
        recentApps = Set([frontApp].compactMap(\.self))
        return Self.pause(withoutInput: PowerSource.secondsWithoutInput, at: pace)
    }

    /// Nobody copies without the keyboard or the pointer, so the checks come quickly only while someone uses them.
    static func pause(withoutInput seconds: Double, at pace: Pace) -> Duration {
        seconds < 5
            ? pace == .saving ? .milliseconds(600) : .milliseconds(250)
            : pace == .saving ? .milliseconds(1500) : .seconds(1)
    }

    private func capture(from app: SourceApp?, isManual: Bool) {
        let content: PasteboardContent
        do {
            content = try PasteboardReader.read(pasteboard, maxBytes: settings.maxItemMegabytes * 1_000_000)
        } catch {
            if error == .denied, !isManual {
                // One failure can be an app that never delivered. Several in a row are macOS refusing.
                denialCount += 1
                if denialCount >= 3 { status = .blocked }
            } else if isManual {
                onMessage(Self.explanation(error), "exclamationmark.circle")
            } else if error == .tooLarge {
                onMessage("Too large to save", "exclamationmark.circle")
            }
            return
        }
        denialCount = 0
        let (date, eraseCount, skipsSecrets) = (Date.now, self.eraseCount, settings.skipsSecrets && !isManual)
        Task {
            do {
                let clip = try await Self.build(content, source: app, skipsSecrets: skipsSecrets)
                guard eraseCount == self.eraseCount, isManual || !settings.skippedKinds.contains(clip.kind) else {
                    return
                }
                try await add(clip, at: date)
            } catch let reason as SkipReason {
                if isManual { onMessage(Self.explanation(reason), "exclamationmark.circle") }
            } catch {
                report(error, "Could not save the last copy. Check the free space on this Mac.")
            }
        }
    }

    private func add(_ clip: NewClip, at date: Date = .now) async throws {
        onSave(try await store.save(clip, at: date))
        problem = nil
        if let maxBytes { try await store.removeExpired(olderThan: nil, maxBytes: maxBytes) }
        await reload()
    }

    @concurrent private nonisolated static func build(
        _ content: PasteboardContent, source: SourceApp?, skipsSecrets: Bool
    ) async throws -> NewClip {
        try ClipBuilder.build(content, source: source, skipsSecrets: skipsSecrets)
    }

    private static func explanation(_ reason: SkipReason) -> String {
        switch reason {
        case .markedPrivate: "The app marked this copy as private"
        case .ignoredApp: "This app is on your ignored list"
        case .looksSecret: "This looks like a password or key"
        case .tooLarge: "Too large to save"
        case .nothingToSave: "Nothing on the clipboard to save"
        case .denied: "macOS did not allow reading the clipboard"
        }
    }

    private static var frontmostApp: SourceApp? {
        guard let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier else { return nil }
        return SourceApp(bundleID: id, name: app.localizedName ?? id)
    }

    // MARK: Reading

    public func reload() async {
        do {
            recent = try await store.clips(ClipQuery())
            categories = try await store.categories()
            sources = try await store.sources()
            revision += 1
        } catch {
            report(error, "Could not read the clipboard history.")
        }
    }

    public func thumbnail(for clip: Clip) async -> NSImage? {
        guard let hash = clip.thumbnailHash else { return nil }
        if let image = thumbnails.object(forKey: hash as NSString) { return image }
        guard let data = try? await store.data(for: hash), let image = NSImage(data: data) else { return nil }
        let pixels = image.representations.map { $0.pixelsWide * $0.pixelsHigh }.max() ?? 0
        thumbnails.setObject(image, forKey: hash as NSString, cost: pixels * 4)
        return image
    }

    /// Pictures come back from the disk when they are shown again.
    public func releaseMemory() { thumbnails.removeAllObjects() }

    // MARK: Using clips

    @discardableResult
    public func copy(_ clip: Clip, plainText: Bool = false) async -> Bool {
        do {
            let representations = try await store.representations(of: clip.id)
            guard write(representations, plainText: plainText) else {
                onMessage("This item is no longer available", "exclamationmark.circle")
                return false
            }
            showCopied(clip.id)
            try await store.touch(clip.id)
            return true
        } catch {
            report(error, "Could not copy this item.")
            return false
        }
    }

    /// The clip moves to the front of the list only after its place has said that it was copied.
    private func showCopied(_ id: Int64) {
        copiedTask?.cancel()
        copiedID = id
        copiedTask = Task {
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled else { return }
            copiedID = nil
            await reload()
        }
    }

    /// Copies, then presses Command-V in the front app when the user turned that on and allowed it.
    /// - Parameter isInSight: The list shows by itself that the clip was copied.
    public func use(_ clip: Clip, plainText: Bool = false, isInSight: Bool = false) async {
        guard await copy(clip, plainText: plainText) else { return }
        // In front of itself the app has nowhere to paste.
        guard settings.pastesDirectly, keyPoster.isAllowed, !NSApplication.shared.isActive else {
            if !isInSight { onMessage("Copied", "checkmark.circle.fill") }
            return
        }
        // Lets the front app get the keyboard back first.
        try? await Task.sleep(for: .milliseconds(120))
        keyPoster.paste()
    }

    public var canPaste: Bool { keyPoster.isAllowed }
    public func requestPasteAccess() { keyPoster.requestAccess() }

    /// Puts new text on the clipboard. The watcher saves it like any other copy.
    public func copyText(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// The same for a picture.
    public func copyPicture(_ png: Data) {
        pasteboard.clearContents()
        pasteboard.setData(png, forType: .png)
    }

    func open(_ clip: Clip) async {
        guard clip.kind == .url, let url = TextClassifier.webURL(clip.excerpt) else { return }
        NSWorkspace.shared.open(url)
    }

    func files(of clip: Clip) async -> [ScopedFile] {
        guard clip.kind == .file else { return [] }
        return Self.files((try? await store.representations(of: clip.id)) ?? [])
    }

    private func write(_ representations: [ClipRepresentation], plainText: Bool) -> Bool {
        let objects: [any NSPasteboardWriting]
        let files = Self.files(representations)
        if representations.contains(where: { $0.type == ClipBuilder.fileURLType }) {
            guard !files.isEmpty else { return false }
            objects =
                plainText
                ? [files.map { $0.url.path(percentEncoded: false) }.joined(separator: "\n") as NSString]
                : files.map { $0.url as NSURL }
        } else {
            let items = Dictionary(grouping: representations, by: \.itemIndex).sorted { $0.key < $1.key }.compactMap {
                entry -> NSPasteboardItem? in
                let item = NSPasteboardItem()
                let kept = plainText ? entry.value.filter { $0.type == PasteboardReader.text } : entry.value
                for representation in kept { item.setData(representation.data, forType: .init(representation.type)) }
                return kept.isEmpty ? nil : item
            }
            guard !items.isEmpty else { return plainText ? write(representations, plainText: false) : false }
            objects = items
        }
        pasteboard.clearContents()
        let didWrite = pasteboard.writeObjects(objects)
        // This is the app's own copy, so the watcher must not see it as new.
        lastCount = pasteboard.changeCount
        return didWrite
    }

    private static func files(_ representations: [ClipRepresentation]) -> [ScopedFile] {
        representations.filter { $0.type == ClipBuilder.bookmarkType }.compactMap { FileBookmark.resolve($0.data) }
    }

    // MARK: Organizing

    public func setPinned(_ isPinned: Bool, _ clip: Clip) async {
        await change { try await $0.setPinned(isPinned, clip.id) }
    }

    public func setFavorite(_ isFavorite: Bool, _ clip: Clip) async {
        await change { try await $0.setFavorite(isFavorite, clip.id) }
    }

    public func addCategory(_ name: String, to clip: Clip? = nil) async {
        await change {
            guard let category = try await $0.addCategory(name), let clip else { return }
            try await $0.setCategory(category.id, isMember: true, clip: clip.id)
        }
    }

    public func deleteCategory(_ category: ClipCategory) async {
        await change { try await $0.deleteCategory(category.id) }
    }

    public func setCategory(_ category: ClipCategory, isMember: Bool, _ clip: Clip) async {
        await change { try await $0.setCategory(category.id, isMember: isMember, clip: clip.id) }
    }

    public func delete(_ clip: Clip) async {
        await change { try await $0.delete(clip.id) }
    }

    /// Adds a screenshot file to the history.
    public func saveScreenshot(_ data: Data, type: String, title: String) async {
        let eraseCount = self.eraseCount
        guard let clip = await Self.buildScreenshot(data, type: type, title: title), eraseCount == self.eraseCount
        else {
            return
        }
        do {
            try await add(clip)
        } catch {
            report(error, "Could not save the screenshot.")
        }
    }

    @concurrent private nonisolated static func buildScreenshot(_ data: Data, type: String, title: String) async
        -> NewClip?
    {
        ClipBuilder.image(data, type: type, origin: .screenshot, title: title)
    }

    public func setRecognizedText(_ text: String?, _ id: Int64) async {
        await change { try await $0.setRecognizedText(text, id) }
    }

    public func eraseAll() async {
        eraseCount += 1
        thumbnails.removeAllObjects()
        await change { try await $0.eraseAll() }
    }

    public func purge() {
        lastPurge = .now
        let (date, maxBytes) = (Self.oldestDate(days: settings.retentionDays), maxBytes)
        guard date != nil || maxBytes != nil else { return }
        Task { await change { try await $0.removeExpired(olderThan: date, maxBytes: maxBytes) } }
    }

    /// How many clips these limits would remove now.
    public func excess(days: Int, megabytes: Int) async -> Int {
        let (date, bytes) = (Self.oldestDate(days: days), Self.bytes(megabytes))
        return (try? await store.expired(olderThan: date, maxBytes: bytes).count) ?? 0
    }

    private var maxBytes: Int? { Self.bytes(settings.maxHistoryMegabytes) }

    private static func bytes(_ megabytes: Int) -> Int? { megabytes > 0 ? megabytes * 1_000_000 : nil }

    private static func oldestDate(days: Int) -> Date? {
        days > 0 ? Date.now.addingTimeInterval(-Double(days) * 86_400) : nil
    }

    private func change(_ work: @Sendable (ClipStore) async throws -> Void) async {
        do {
            try await work(store)
            await reload()
        } catch {
            report(error, "Could not change the clipboard history.")
        }
    }

    private func report(_ error: any Error, _ message: String) {
        Log.app.error("Clipboard: \(String(describing: error), privacy: .private)")
        problem = message
    }
}
