import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import PlatformKit
import SwiftUI

public typealias DownloadsSettings = PreferenceStore<DownloadsPreferences>

public nonisolated struct DownloadsPreferences: Preferences {
    /// A bookmark of the folder the user picked. Without one nothing is watched.
    var folder: Data?
    var showsBesideNotch = true

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case folder = "downloadsFolder"
        case showsBesideNotch = "downloadsBesideNotch"
    }

    public var restored: Self {
        var result = Self()
        result.folder = folder
        return result
    }
}

/// Files that arrive in a folder the user picked. How far they are comes from the apps that report it to macOS, as
/// Safari and Chrome do for Finder.
@Observable
public final class DownloadsDroplet: Droplet {
    public let info = DropletInfo(
        id: "downloads", name: "Downloads", symbol: "arrow.down.circle",
        summary: "Files on their way to a folder you pick, and the ones that just arrived.", placement: .widget)

    struct Transfer: Identifiable {
        let id: UUID
        var name = ""
        /// `nil` when nobody knows how large it will be.
        var fraction: Double?
    }

    public let settings: DownloadsSettings
    /// The watched folder, or `nil` when none is picked or it is gone.
    private(set) var folder: URL?
    private(set) var running: [Transfer] = []
    /// The newest first, until the app quits.
    private(set) var arrived: [URL] = []
    @ObservationIgnored private var progress: [UUID: Progress] = [:]
    @ObservationIgnored private var watch: FolderWatch?
    @ObservationIgnored private var subscriber: Any?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let present: (IslandNotice) -> Void

    public init(defaults: UserDefaults, present: @escaping (IslandNotice) -> Void) {
        settings = DownloadsSettings(defaults: defaults)
        self.present = present
    }

    public var status: CompactStatus? {
        guard settings.showsBesideNotch, !running.isEmpty else { return nil }
        let known = running.compactMap(\.fraction)
        return CompactStatus(
            symbol: "arrow.down.circle.fill",
            text: known.isEmpty ? "Loading" : Self.percent(known.reduce(0, +) / Double(known.count)), tint: .blue,
            importance: 1)
    }

    public var hasContent: Bool { !running.isEmpty || !arrived.isEmpty }
    public func makeView() -> AnyView { AnyView(DownloadsWidget(info: info, droplet: self)) }

    public func start() {
        stop()
        guard let bookmark = settings.folder,
            let watch = FolderWatch(bookmark: bookmark, onNew: { [weak self] in self?.add($0) })
        else { return }
        self.watch = watch
        folder = watch.url
        // Progress is published for the real path, and Downloads in the app's own container is only a link to it.
        subscriber = Progress.addSubscriber(forFileURL: watch.url.resolvingSymlinksInPath()) {
            [weak self] progress in
            let id = UUID()
            Task { @MainActor in self?.follow(progress, id) }
            return { Task { @MainActor in self?.end(id) } }
        }
    }

    public func stop() {
        if let subscriber { Progress.removeSubscriber(subscriber) }
        subscriber = nil
        watch?.stop()
        watch = nil
        task?.cancel()
        task = nil
        folder = nil
        (progress, running, arrived) = ([:], [], [])
    }

    func choose() {
        do {
            let folder = try FolderWatch.choose(
                from: .downloadsDirectory, message: "Choose the folder where your downloads arrive.")
            guard let folder else { return }
            settings.folder = folder
            start()
        } catch {
            Log.app.error("Folder bookmark failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    func forget() {
        settings.folder = nil
        stop()
    }

    // MARK: On their way

    private func follow(_ progress: Progress, _ id: UUID) {
        guard watch != nil else { return }
        self.progress[id] = progress
        read()
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled, self?.progress.isEmpty == false {
                try? await Task.sleep(for: .milliseconds(500))
                if !Task.isCancelled { self?.read() }
            }
            if !Task.isCancelled { self?.task = nil }
        }
    }

    private func end(_ id: UUID) {
        progress[id] = nil
        read()
    }

    private func read() {
        let new = progress.filter { !$0.value.isFinished }.map { id, progress in
            // `fileURL` is still empty for a moment at the start, but `userInfo` has it already.
            Transfer(
                id: id, name: Self.name(progress.userInfo[.fileURLKey] as? URL),
                fraction: progress.isIndeterminate ? nil : (progress.fractionCompleted * 100).rounded() / 100)
        }
        .sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
        if new != running { running = new }
    }

    /// Without the ending that a browser adds until the file is complete.
    static func name(_ url: URL?) -> String {
        guard let url else { return "File" }
        let isUnfinished = ["crdownload", "download", "part"].contains(url.pathExtension.lowercased())
        return (isUnfinished ? url.deletingPathExtension() : url).lastPathComponent
    }

    static func percent(_ fraction: Double) -> String { fraction.formatted(.percent.precision(.fractionLength(0))) }

    // MARK: Arrived

    func add(_ files: [URL]) {
        guard let first = files.first else { return }
        arrived = Array((files + arrived.filter { !files.contains($0) }).prefix(5))
        let count = files.count
        present(
            IslandNotice(
                kind: .download, count: count, duration: .seconds(5), open: { [weak self] in self?.show(first) }
            ) {
                AnyView(DownloadNotice(file: first, count: count) { self.show(first) })
            })
    }

    /// Finder opens it, so that macOS checks a downloaded app as usual.
    func show(_ file: URL) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
}

extension DownloadsDroplet.Transfer: Equatable {}

private struct DownloadNotice: View {
    @Environment(\.showsNoticePreview) private var showsPreview
    let file: URL
    let count: Int
    let show: () -> Void

    var body: some View {
        HStack(spacing: Spacing.medium) {
            if showsPreview, count == 1 {
                FileIcon(file: file).frame(width: 38, height: 38)
            } else {
                Image(systemName: "arrow.down.circle.fill").font(.title2).foregroundStyle(.blue)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(showsPreview && count == 1 ? file.lastPathComponent : NoticeKind.download.summary(count))
                    .font(.headline).lineLimit(1).truncationMode(.middle)
                Text("Just arrived").font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("Show", action: show).quietButton().controlSize(.small)
        }
    }
}

private struct FileIcon: View {
    let file: URL

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: file.path(percentEncoded: false)))
            .resizable().scaledToFit()
            // Documents are white, and so are the cards in the light look.
            .shadow(color: .black.opacity(0.3), radius: 1)
            .accessibilityHidden(true)
    }
}

private struct DownloadsWidget: View {
    let info: DropletInfo
    let droplet: DownloadsDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            WidgetHeader(info: info)
            ViewThatFits(in: .vertical) {
                ForEach([5, 4, 3, 2, 1], id: \.self) { rows($0) }
            }
            Spacer(minLength: 0)
        }
    }

    private func rows(_ limit: Int) -> some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            let running = droplet.running.prefix(limit)
            ForEach(running) { transfer in
                VStack(alignment: .leading, spacing: Spacing.tiny) {
                    HStack {
                        Text(transfer.name).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: Spacing.tiny)
                        Text(transfer.fraction.map(DownloadsDroplet.percent) ?? "").monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    if let fraction = transfer.fraction { Meter(fraction, color: .blue) }
                }
                .accessibilityElement(children: .combine)
            }
            ForEach(droplet.arrived.prefix(limit - running.count), id: \.self) { file in
                Button {
                    droplet.show(file)
                } label: {
                    HStack(spacing: Spacing.snug) {
                        FileIcon(file: file).frame(width: 16, height: 16)
                        Text(file.lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Show in Finder")
            }
        }
        .font(.detail)
    }
}

public struct DownloadsOptions: View {
    private let droplet: DownloadsDroplet

    public init(droplet: DownloadsDroplet) { self.droplet = droplet }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Section {
            LabeledContent("Folder") {
                HStack {
                    if let folder = droplet.folder {
                        Text(folder.lastPathComponent).foregroundStyle(.secondary)
                        Button("Stop") { droplet.forget() }
                    }
                    Button(droplet.folder == nil ? "Choose…" : "Change…") { droplet.choose() }
                }
            }
            if settings.folder != nil, droplet.folder == nil {
                Text("The folder you picked is no longer available. Choose it again.").foregroundStyle(.orange)
            }
            Toggle("Progress beside the notch", isOn: $settings.showsBesideNotch)
        } footer: {
            Text(
                "Only file names are read. Progress shows for apps that report it to macOS."
            )
        }
    }
}
