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
    @ObservationIgnored private var watch: FolderWatch?
    @ObservationIgnored private var task: Task<Void, Never>?
    private nonisolated static let maxBytes = 100_000_000

    public init(clipboard: ClipboardService, settings: CaptureSettings) {
        self.clipboard = clipboard
        self.settings = settings
    }

    public func start() {
        stop()
        guard let bookmark = settings.screenshotFolder else { return }
        // Pictures that were already there stay out of the history.
        watch = FolderWatch(bookmark: bookmark) { [weak self] files in
            let previous = self?.task
            self?.task = Task {
                await previous?.value
                await self?.save(files)
            }
        }
        url = watch?.url
    }

    public func stop() {
        task?.cancel()
        watch?.stop()
        watch = nil
        url = nil
    }

    public func choose() {
        do {
            let folder = try FolderWatch.choose(
                from: .desktopDirectory,
                message:
                    "Choose the folder where your screenshots are saved. New images there are added to your history."
            )
            guard let folder else { return }
            settings.screenshotFolder = folder
            start()
        } catch {
            Log.app.error("Folder bookmark failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    public func forget() {
        settings.screenshotFolder = nil
        stop()
    }

    private func save(_ files: [URL]) async {
        let new = files.filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }
        // Many images at once is a copy or a sync, not a screenshot.
        guard new.count <= 5 else { return }
        for file in new where !Task.isCancelled {
            guard let data = await Self.read(file), let type = UTType(filenameExtension: file.pathExtension) else {
                continue
            }
            await clipboard.saveScreenshot(
                data, type: type.identifier, title: file.deletingPathExtension().lastPathComponent)
        }
    }

    @concurrent private nonisolated static func read(_ file: URL) async -> Data? {
        let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values?.isRegularFile == true, let size = values?.fileSize, (1...maxBytes).contains(size) else {
            return nil
        }
        return try? Data(contentsOf: file)
    }
}
