import AppKit
import CoreKit
import Observation
import PersistenceKit
import PlatformKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

public struct TrayItem: Identifiable {
    public let record: TrayRecord
    /// `nil` when the file was deleted, or is on a disk that is not connected.
    let file: ScopedFile?

    public var id: Int64 { record.id }
    var url: URL? { file?.url }
}

public typealias TraySettings = PreferenceStore<TrayPreferences>

public nonisolated struct TrayPreferences: Preferences {
    /// Days until an item leaves the tray on its own. 0 keeps it.
    public var keepDays = 0

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable { case keepDays = "trayKeepDays" }
}

/// Holds files for later. It keeps references, so the user's own files never move and are never deleted.
@Observable
public final class TrayService {
    static let limit = 200

    public private(set) var items: [TrayItem] = []
    public private(set) var problem: String?
    var selection: Set<Int64> = []
    /// The file that the main window shows in large.
    var previewed: TrayItem?
    public let settings: TraySettings

    @ObservationIgnored private let store: TrayStore
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private let thumbnails = NSCache<NSNumber, NSImage>()
    @ObservationIgnored private let promiseQueue = OperationQueue()

    public init(store: TrayStore, pasteboard: NSPasteboard, settings: TraySettings) {
        self.settings = settings
        self.store = store
        self.pasteboard = pasteboard
        thumbnails.countLimit = 60
    }

    public func start() async {
        do {
            try await store.removeUnusedFiles()
        } catch {
            Log.app.error("Tray cleanup failed: \(error.localizedDescription, privacy: .private)")
        }
        await reload()
    }

    public func reload() async {
        do {
            let known = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
            var records = try await store.items()
            if settings.keepDays > 0 {
                let limit = Date.now.addingTimeInterval(-86_400 * Double(settings.keepDays))
                for record in records where !record.isPinned && record.addedAt < limit {
                    try await store.remove(record)
                }
                records = try await store.items()
            }
            items = records.map { record in
                if let item = known[record.id], let url = item.url, FileManager.default.fileExists(atPath: url.filePath)
                {
                    return TrayItem(record: record, file: item.file)
                }
                return TrayItem(record: record, file: resolve(record))
            }
            selection.formIntersection(items.map(\.id))
            if let old = previewed { previewed = items.first { $0.id == old.id && $0.file != nil } }
            problem = nil
        } catch {
            report(error, "Could not read the tray.")
        }
    }

    private func resolve(_ record: TrayRecord) -> ScopedFile? {
        switch record.location {
        case .bookmark(let data): return FileBookmark.resolve(data)
        case .owned(let name):
            let url = store.directory.appending(path: name)
            return FileManager.default.fileExists(atPath: url.filePath) ? ScopedFile(url) : nil
        }
    }

    // MARK: Adding

    /// Accepts a drop. Returns `false` when it holds nothing the tray can keep.
    public func accept(_ pasteboard: NSPasteboard) -> Bool {
        guard items.count < Self.limit else {
            problem = "The tray is full. Remove something first."
            return false
        }
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        if let urls, !urls.isEmpty { return accept(urls) }
        if let receivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
            !receivers.isEmpty
        {
            return receivers.map(receive).contains(true)
        }
        if let data = pasteboard.data(forType: .png) { return save(data, as: "Image.png") }
        if let data = pasteboard.data(forType: .tiff) { return save(data, as: "Image.tiff") }
        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            return save(Data(text.utf8), as: "Text.txt")
        }
        return false
    }

    func accept(_ urls: [URL]) -> Bool {
        let files = urls.prefix(max(Self.limit - items.count, 0)).map(ScopedFile.init)
        guard !files.isEmpty else { return false }
        Task { await add(files) }
        return true
    }

    private func add(_ files: [ScopedFile]) async {
        do {
            let known = Set(items.compactMap(\.url))
            for file in files where !known.contains(file.url) {
                let type = try? file.url.resourceValues(forKeys: [.contentTypeKey]).contentType
                try await store.add(
                    name: file.url.lastPathComponent, type: (type ?? .data).identifier,
                    location: .bookmark(try FileBookmark.create(for: file.url)))
            }
            await reload()
        } catch {
            report(error, "Could not add this file to the tray.")
        }
    }

    /// Some apps, such as Photos and Mail, write the dragged file only once it is dropped.
    private func receive(_ receiver: NSFilePromiseReceiver) -> Bool {
        guard let folder = try? store.makeFolder() else { return false }
        receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: promiseQueue) {
            [weak self] url, error in
            let didFail = error != nil
            Task { @MainActor in
                if didFail {
                    self?.problem = "The other app did not deliver the file."
                } else {
                    await self?.addOwned(url)
                }
            }
        }
        return true
    }

    private func save(_ data: Data, as name: String) -> Bool {
        do {
            let url = try store.makeFolder().appending(path: name)
            try data.write(to: url)
            Task { await addOwned(url) }
            return true
        } catch {
            report(error, "Could not save this to the tray. Check the free space on this Mac.")
            return false
        }
    }

    private func addOwned(_ url: URL) async {
        do {
            let folder = url.deletingLastPathComponent().lastPathComponent
            try await store.add(
                name: url.lastPathComponent, type: (UTType(filenameExtension: url.pathExtension) ?? .data).identifier,
                location: .owned("\(folder)/\(url.lastPathComponent)"))
            await reload()
        } catch {
            report(error, "Could not add this file to the tray.")
        }
    }

    // MARK: Using

    /// The selected items when `item` is one of them, otherwise only `item`.
    func targets(for item: TrayItem) -> [TrayItem] {
        selection.contains(item.id) ? items.filter { selection.contains($0.id) } : [item]
    }

    var actionTargets: [TrayItem] {
        selection.isEmpty ? items : items.filter { selection.contains($0.id) }
    }

    func click(_ item: TrayItem, extends: Bool) {
        if extends {
            if selection.remove(item.id) == nil { selection.insert(item.id) }
        } else {
            selection = selection == [item.id] ? [] : [item.id]
        }
    }

    func open(_ item: TrayItem) {
        if let url = item.url { NSWorkspace.shared.open(url) }
    }

    func reveal(_ items: [TrayItem]) {
        NSWorkspace.shared.activateFileViewerSelecting(items.compactMap(\.url))
    }

    func copy(_ items: [TrayItem]) {
        let urls = items.compactMap { $0.url as NSURL? }
        guard !urls.isEmpty else { return }
        pasteboard.clearContents()
        pasteboard.writeObjects(urls)
    }

    func airDrop(_ items: [TrayItem]) {
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: items.compactMap(\.url))
    }

    func setPinned(_ isPinned: Bool, _ items: [TrayItem]) async {
        await change { store in for item in items { try await store.setPinned(isPinned, item.id) } }
    }

    func remove(_ items: [TrayItem]) async {
        let records = items.map(\.record)
        await change { store in for record in records { try await store.remove(record) } }
    }

    /// Removes everything that is not pinned.
    public func clear() async {
        await remove(items.filter { !$0.record.isPinned })
    }

    public func releaseMemory() { thumbnails.removeAllObjects() }

    func thumbnail(for item: TrayItem) async -> NSImage? {
        let key = NSNumber(value: item.id)
        if let image = thumbnails.object(forKey: key) { return image }
        guard let file = item.file, let image = await Self.thumbnail(of: file) else { return nil }
        let result = NSImage(cgImage: image, size: .zero)
        thumbnails.setObject(result, forKey: key)
        return result
    }

    @concurrent private nonisolated static func thumbnail(of file: ScopedFile) async -> CGImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: file.url, size: CGSize(width: 96, height: 96), scale: 2, representationTypes: .all)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
    }

    private func change(_ work: (TrayStore) async throws -> Void) async {
        let failure: (any Error)?
        do {
            try await work(store)
            failure = nil
        } catch {
            failure = error
        }
        // Reading the list again clears an old problem, so a new one is told after it.
        await reload()
        if let failure { report(failure, "Could not change the tray.") }
    }

    private func report(_ error: any Error, _ message: String) {
        Log.app.error("Tray: \(String(describing: error), privacy: .private)")
        problem = message
    }
}

extension URL {
    fileprivate var filePath: String { path(percentEncoded: false) }
}
