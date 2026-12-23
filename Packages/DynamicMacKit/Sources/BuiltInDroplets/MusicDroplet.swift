import AppKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI

@Observable
public final class MusicDroplet: Droplet {
    public let info = DropletInfo(
        id: "music", name: "Now Playing", symbol: "music.note", summary: "Controls for Music and Spotify.",
        placement: .widget)

    private(set) var player: MusicPlayer?
    private(set) var track: MusicPlayer.Track?
    private(set) var artwork: NSImage?
    private(set) var isDenied = false
    @ObservationIgnored private var allowed: Set<String> = []

    public init() {}

    public func start() {}

    public func stop() {
        (player, track, artwork, isDenied) = (nil, nil, nil, false)
    }

    public func makeView() -> AnyView { AnyView(MusicWidget(info: info, droplet: self)) }

    func refresh() async {
        let running = MusicPlayer.all.filter(\.isRunning)
        var current: (player: MusicPlayer, track: MusicPlayer.Track)?
        isDenied = false
        for player in running {
            if !allowed.contains(player.bundleID) {
                guard await MusicPlayer.requestPermission(for: player.bundleID) else {
                    isDenied = true
                    continue
                }
                allowed.insert(player.bundleID)
            }
            guard let track = player.track() else { continue }
            // A playing app wins over a paused one.
            if current == nil || track.isPlaying { current = (player, track) }
            if track.isPlaying { break }
        }
        if current?.track.title != track?.title || current?.player != player { artwork = current?.player.artwork() }
        player = current?.player
        track = current?.track
    }

    func send(_ command: MusicPlayer.Command) {
        player?.send(command)
        Task { await refresh() }
    }
}

private struct MusicWidget: View {
    let info: DropletInfo
    let droplet: MusicDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let track = droplet.track {
                HStack(spacing: 10) {
                    cover
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title).font(.callout.weight(.semibold)).lineLimit(1)
                        Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                ProgressView(value: min(max(track.position / max(track.duration, 1), 0), 1))
                    .controlSize(.mini)
                    .accessibilityLabel("Song position")
                HStack {
                    Spacer()
                    IconButton("Previous", symbol: "backward.fill") { droplet.send(.previous) }
                    IconButton(track.isPlaying ? "Pause" : "Play", symbol: track.isPlaying ? "pause.fill" : "play.fill")
                    {
                        droplet.send(.playPause)
                    }
                    IconButton("Next", symbol: "forward.fill") { droplet.send(.next) }
                    Spacer()
                }
            } else {
                WidgetHeader(info: info)
                Text(
                    droplet.isDenied
                        ? "Allow DynamicMac under Automation in System Settings."
                        : "Play something in Music or Spotify."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        // Asks only while the widget is on screen.
        .task {
            while !Task.isCancelled {
                await droplet.refresh()
                try? await Task.sleep(for: .seconds(droplet.isDenied ? 30 : 2))
            }
        }
    }

    private var cover: some View {
        ZStack {
            if let artwork = droplet.artwork {
                Image(nsImage: artwork).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .foregroundStyle(.pink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.pink.opacity(0.18))
            }
        }
        .frame(width: 34, height: 34)
        .clipShape(.rect(cornerRadius: 7, style: .continuous))
        .accessibilityHidden(true)
    }
}
