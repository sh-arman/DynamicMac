import AppKit
import ClipboardKit
import CoreKit
import Observation
import PlatformKit
import UniformTypeIdentifiers

/// Adds new images in a folder the user picked to the history. macOS offers no notification for a new screenshot.
@Observable
public final class ScreenshotFolder {
    /// The watched folder, or `nil` when none is picked or it is gone.
    public private(set) var url: URL?

    @ObservationIgnored private let clipboard: ClipboardService
    @ObservationIgnored private let settings: CaptureSettings
    @ObservationIgnored private var folder: ScopedFile?
    @ObservationIgnored private var source: (any DispatchSourceFileSystemObject)?
    @ObservationIgnored private var known: Set<String> = []
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    private nonisolated static let maxBytes = 100_000_000

    public init(clipboard: ClipboardService, settings: CaptureSettings) {
        self.clipboard = clipboard
        self.settings = settings
    }

    public func start() {
        stop()
        guard let bookmark = settings.screenshotFolder, let folder = FileBookmark.resolve(bookmark) else { return }
        let descriptor = open(folder.url.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { return }
        self.folder = folder
        url = folder.url
        // Pictures that were already there stay out of the history.
        known = Set(images().map(\.lastPathComponent))
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.changed() } }
        source.setCancelHandler { Darwin.close(descriptor) }
        source.resume()
        self.source = source
    }

    public func stop() {
        scanTask?.cancel()
        source?.cancel()
        source = nil
        folder = nil
        url = nil
    }

    public func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = .desktopDirectory
        panel.prompt = "Watch Folder"
        panel.message =
            "Choose the folder where your screenshots are saved. New images there are added to your history."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            settings.screenshotFolder = try FileBookmark.create(for: url)
            start()
        } catch {
            Log.app.error("Folder bookmark failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    public func forget() {
        settings.screenshotFolder = nil
        stop()
    }

    private func changed() {
        scanTask?.cancel()
        scanTask = Task { [weak self] in
            // Waits until macOS has finished writing the file.
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            await self?.scan()
        }
    }

    private func scan() async {
        let new = images().filter { !known.contains($0.lastPathComponent) }
        known.formUnion(new.map(\.lastPathComponent))
        // Many images at once is a copy or a sync, not a screenshot.
        guard new.count <= 5 else { return }
        for file in new {
            guard let data = await Self.read(file), let type = UTType(filenameExtension: file.pathExtension) else {
                continue
            }
            await clipboard.saveScreenshot(
                data, type: type.identifier, title: file.deletingPathExtension().lastPathComponent)
        }
    }

    private func images() -> [URL] {
        guard let folder else { return [] }
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder.url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        return (files ?? []).filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }
    }

    @concurrent private nonisolated static func read(_ file: URL) async -> Data? {
        let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values?.isRegularFile == true, let size = values?.fileSize, (1...maxBytes).contains(size) else {
            return nil
        }
        return try? Data(contentsOf: file)
    }
}
