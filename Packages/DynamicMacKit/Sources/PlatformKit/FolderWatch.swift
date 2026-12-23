import AppKit
import CoreKit

/// Tells about new files directly in a folder that the user picked.
@MainActor public final class FolderWatch {
    public let url: URL
    private let folder: ScopedFile
    private let source: any DispatchSourceFileSystemObject
    private let onNew: ([URL]) -> Void
    private var known: Set<String> = []
    private var task: Task<Void, Never>?
    /// What browsers call a file while it is on its way.
    private nonisolated static let unfinished: Set = ["crdownload", "download", "part", "partial", "opdownload", "tmp"]

    /// `nil` when the folder is gone. Files that are already there are not new.
    public init?(bookmark: Data, onNew: @escaping ([URL]) -> Void) {
        guard let folder = FileBookmark.resolve(bookmark) else { return nil }
        let descriptor = open(folder.url.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        self.folder = folder
        self.onNew = onNew
        url = folder.url
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        known = Set(files().map(\.lastPathComponent))
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.changed() } }
        source.setCancelHandler { Darwin.close(descriptor) }
        source.resume()
    }

    public func stop() {
        task?.cancel()
        source.cancel()
    }

    /// Asks for a folder and returns its bookmark.
    public static func choose(from start: URL, message: String) throws -> Data? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = start
        panel.prompt = "Watch Folder"
        panel.message = message
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return try FileBookmark.create(for: url)
    }

    private func changed() {
        task?.cancel()
        task = Task { [weak self] in
            // Waits until macOS has finished writing the file.
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, let self else { return }
            let files = files()
            let new = files.filter { !known.contains($0.lastPathComponent) }
            known = Set(files.map(\.lastPathComponent))
            if !new.isEmpty { onNew(new) }
        }
    }

    /// The files that are complete. A browser may keep the final name empty until it has everything.
    private func files() -> [URL] {
        let all =
            (try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey], options: .skipsHiddenFiles))
            ?? []
        let started = Set(
            all.filter { Self.unfinished.contains($0.pathExtension.lowercased()) }
                .map { $0.deletingPathExtension().lastPathComponent })
        return all.filter { file in
            guard !Self.unfinished.contains(file.pathExtension.lowercased()),
                !started.contains(file.lastPathComponent)
            else { return false }
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            return values?.isRegularFile != true || values?.fileSize != 0
        }
    }
}
