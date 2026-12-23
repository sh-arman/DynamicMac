import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI

public typealias MusicSettings = PreferenceStore<MusicPreferences>

public nonisolated struct MusicPreferences: Preferences {
    var sources = Set(MediaSource.allCases)
    var showsBesideNotch = true
    var showsArtwork = true

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case sources = "mediaSources"
        case showsBesideNotch = "mediaBesideNotch"
        case showsArtwork = "mediaArtwork"
    }
}

@Observable
public final class MusicDroplet: Droplet {
    public let info = DropletInfo(
        id: "music", name: "Now Playing", symbol: "music.note",
        summary: "Music, Spotify, and YouTube in Safari and Chrome.", placement: .widget, startsWide: true)

    let settings: MusicSettings
    private(set) var source: MediaSource?
    private(set) var track: MediaSource.Track?
    private(set) var artwork: NSImage?
    private(set) var access: [MediaSource: Automation.Access] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var isRefreshing = false
    /// How many open widgets refresh this themselves.
    @ObservationIgnored private var watchers = 0

    /// The sources this build may control.
    static let available = MediaSource.allCases.filter { Automation.permittedApps.contains($0.bundleID) }

    public init(defaults: UserDefaults) {
        settings = MusicSettings(defaults: defaults)
    }

    public var status: CompactStatus? {
        guard settings.showsBesideNotch, let track, track.isPlaying else { return nil }
        return CompactStatus(symbol: "music.note", text: track.title, tint: .pink)
    }

    public func start() {
        guard task == nil, !Self.available.isEmpty else { return }
        // Slow while closed. The open widget refreshes faster.
        task = Task { [weak self] in
            while !Task.isCancelled {
                if let self, watchers == 0, settings.showsBesideNotch { await refresh() }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
        (source, track, artwork) = (nil, nil, nil)
    }

    public func makeView() -> AnyView { AnyView(MusicWidget(info: info, droplet: self)) }

    /// Running apps the user has not decided about yet.
    var undecided: [MediaSource] { active.filter { access[$0] == .undecided } }

    private var active: [MediaSource] { Self.available.filter(settings.sources.contains) }

    func connect(_ sources: [MediaSource]) async {
        for source in sources { access[source] = await Automation.access(to: source.bundleID, asking: true) }
        await refresh()
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        var found: [(source: MediaSource, track: MediaSource.Track)] = []
        for source in Self.available {
            guard Automation.isRunning(source.bundleID) else {
                if access[source] != .notRunning { access[source] = .notRunning }
                continue
            }
            let answer = await Automation.access(to: source.bundleID, asking: false)
            if access[source] != answer { access[source] = answer }
            guard answer == .granted, settings.sources.contains(source), let track = source.track() else { continue }
            found.append((source, track))
        }
        // What plays wins, then what was shown before.
        let current =
            found.first(where: \.track.isPlaying) ?? found.first { $0.source == source } ?? found.first
        let isNew = current?.track.title != track?.title || current?.source != source
        if source != current?.source { source = current?.source }
        if track != current?.track { track = current?.track }
        if isNew { artwork = settings.showsArtwork ? current.flatMap { $0.source.artwork(of: $0.track) } : nil }
    }

    /// Keeps an open widget current. AppleScript blocks the main thread, so the first look waits until the island
    /// has opened, and a silent player is asked less often.
    func watch() async {
        watchers += 1
        defer { watchers -= 1 }
        try? await Task.sleep(for: .milliseconds(600))
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(track?.isPlaying == true ? 2 : 5))
        }
    }

    func send(_ command: MediaSource.Command) {
        guard let source, let track else { return }
        source.send(command, to: track)
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            await refresh()
        }
    }
}

private struct MusicWidget: View {
    let info: DropletInfo
    let droplet: MusicDroplet

    var body: some View {
        Group {
            if let track = droplet.track, let source = droplet.source {
                HStack(spacing: Spacing.medium) {
                    cover(source)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(track.title).font(.callout.weight(.semibold)).lineLimit(1)
                        Text(track.artist.isEmpty ? source.name : "\(track.artist) · \(source.name)")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        if track.isControllable { controls(track) } else { hint(source) }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: Spacing.snug) {
                    WidgetHeader(info: info)
                    if !droplet.undecided.isEmpty {
                        Prompt(
                            "Shows what plays in \(droplet.undecided.map(\.name).formatted(.list(type: .and))).",
                            symbol: "play.circle.fill"
                        ) { Button("Connect") { Task { await droplet.connect(droplet.undecided) } } }
                    } else {
                        Prompt(
                            MusicDroplet.available.isEmpty ? "Not available in this version." : "Nothing is playing.",
                            symbol: "play.circle.fill")
                    }
                }
            }
        }
        .task { await droplet.watch() }
    }

    private func hint(_ source: MediaSource) -> some View {
        Text(source.javaScriptHint).font(.caption2).foregroundStyle(.secondary).lineLimit(3)
    }

    @ViewBuilder private func controls(_ track: MediaSource.Track) -> some View {
        SeekBar(position: track.position, duration: track.duration) { droplet.send(.seek($0)) }
        HStack(spacing: Spacing.hair) {
            IconButton("Previous", symbol: "backward.fill") { droplet.send(.previous) }
            IconButton(track.isPlaying ? "Pause" : "Play", symbol: track.isPlaying ? "pause.fill" : "play.fill") {
                droplet.send(.playPause)
            }
            IconButton("Next", symbol: "forward.fill") { droplet.send(.next) }
            Spacer()
            if track.duration > 0 {
                Text("\(TimerDroplet.format(track.position)) / \(TimerDroplet.format(track.duration))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private func cover(_ source: MediaSource) -> some View {
        ZStack {
            if let artwork = droplet.artwork {
                Image(nsImage: artwork).resizable().scaledToFill()
            } else {
                AppIcon(bundleID: source.bundleID).padding(Spacing.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.primary.opacity(0.08))
            }
        }
        .frame(width: 76, height: 76)
        .rounded(Radius.card)
        .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
        .accessibilityHidden(true)
    }
}

/// Shows the position, and jumps where the user clicks or drags.
private struct SeekBar: View {
    let position: Double
    let duration: Double
    let seek: (Double) -> Void
    @State private var dragged: Double?

    var body: some View {
        GeometryReader { proxy in
            let progress = dragged ?? min(max(position / max(duration, 1), 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.15))
                Capsule().fill(.tint).frame(width: proxy.size.width * progress)
            }
            .frame(height: 5)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { dragged = min(max($0.location.x / max(proxy.size.width, 1), 0), 1) }
                    .onEnded { _ in
                        if let dragged { seek(dragged * duration) }
                        dragged = nil
                    })
        }
        .frame(height: 12)
        .disabled(duration <= 0)
        .accessibilityElement()
        .accessibilityLabel("Position")
        .accessibilityValue(TimerDroplet.format(position))
        .accessibilityAdjustableAction { direction in
            seek(min(max(position + (direction == .increment ? 10 : -10), 0), duration))
        }
    }
}

extension MediaSource {
    var javaScriptHint: String {
        self == .chrome
            ? "For controls, turn on View > Developer > Allow JavaScript from Apple Events in Chrome."
            : "For controls, turn on Allow JavaScript from Apple Events in Safari's Developer settings."
    }
}

/// The options for Now Playing in Settings.
public struct MusicOptions: View {
    private let droplet: MusicDroplet

    public init(droplet: MusicDroplet) {
        self.droplet = droplet
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        if MusicDroplet.available.isEmpty {
            Text("This version cannot control other apps.").foregroundStyle(.secondary)
        }
        ForEach(MusicDroplet.available) { source in
            AppRow(
                bundleID: source.bundleID, name: source.name,
                detail: source.isBrowser ? "YouTube and YouTube Music" : nil, access: droplet.access[source],
                isOn: Binding {
                    settings.sources.contains(source)
                } set: {
                    if $0 { settings.sources.insert(source) } else { settings.sources.remove(source) }
                }
            ) { await droplet.connect([source]) }
        }
        .task { await droplet.refresh() }
        Toggle("Show the title beside the notch", isOn: $settings.showsBesideNotch)
        Toggle("Show covers and video pictures", isOn: $settings.showsArtwork)
        if MusicDroplet.available.contains(where: \.isBrowser) {
            Text(
                "To pause, skip and seek in a browser, allow it there once. In Chrome: View > Developer > Allow JavaScript from Apple Events. In Safari: Settings > Advanced > Show features for web developers, then Developer > Allow JavaScript from Apple Events. That setting lets every app you allow under Automation run scripts in your pages. DynamicMac only looks inside YouTube pages."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}
