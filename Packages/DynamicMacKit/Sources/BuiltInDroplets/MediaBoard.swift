import DesignSystem
import SwiftUI

/// The page for music and video: what plays now, and the players it can come from.
public struct MediaBoard: View {
    private let droplet: MusicDroplet

    public init(droplet: MusicDroplet) { self.droplet = droplet }

    public var body: some View {
        ScrollView {
            VStack(spacing: Spacing.medium) {
                droplet.makeView()
                    .frame(height: 150)
                    .padding(Spacing.large)
                    .cardSurface(radius: Radius.widget)
                VStack(spacing: Spacing.medium) {
                    ForEach(MediaSource.allCases.filter { Automation.isInstalled($0.bundleID) }) {
                        MediaRow(droplet: droplet, source: $0)
                    }
                }
                .padding(Spacing.large)
                .cardSurface(radius: Radius.widget)
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.never)
        .whileVisible { await droplet.watch(isWatched: true) }
    }
}

/// What a player or browser can do for the island now.
nonisolated enum MediaState: Equatable {
    case unavailable, missing, off, closed, undecided, denied, connected
    /// Set up, but no page with a player is open.
    case waiting
    /// The browser tells the title and nothing else.
    case titlesOnly

    init(
        isAvailable: Bool, isInstalled: Bool, isUsed: Bool, access: Automation.Access?, isBrowser: Bool,
        isLinked: Bool, wasLinked: Bool, canControl: Bool?
    ) {
        self =
            if !isAvailable { .unavailable } else if !isInstalled { .missing } else if !isUsed { .off } else {
                switch access {
                case .notRunning, nil: wasLinked ? .waiting : .closed
                case _ where isLinked: .connected
                case .undecided: wasLinked ? .waiting : .undecided
                case .denied: wasLinked ? .waiting : .denied
                case .granted where !isBrowser || canControl == true: .connected
                case .granted where canControl == false: .titlesOnly
                case .granted: .waiting
                }
            }
    }

    @MainActor var connection: ConnectionState {
        switch self {
        case .unavailable: .off("Not in this version")
        case .missing: .off("Not installed")
        case .off: .off("Turned off")
        case .closed: .off("Closed")
        case .undecided: .off("Not connected")
        case .denied: .problem("Not allowed")
        case .connected: .connected
        case .waiting: .off("No video open")
        case .titlesOnly: .problem("No controls")
        }
    }
}

extension MusicDroplet {
    func state(of source: MediaSource) -> MediaState {
        MediaState(
            isAvailable: Self.available.contains(source), isInstalled: Automation.isInstalled(source.bundleID),
            isUsed: settings.sources.contains(source), access: access[source], isBrowser: source.isBrowser,
            isLinked: source == .chrome && chrome.isConnected,
            wasLinked: source == .chrome && settings.extensionVersion != nil,
            canControl: tracks[source]?.first?.isControllable)
    }
}

private struct MediaRow: View {
    let droplet: MusicDroplet
    let source: MediaSource

    var body: some View {
        let state = droplet.state(of: source)
        HStack(spacing: Spacing.medium) {
            AppIcon(bundleID: source.bundleID).frame(width: 26, height: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(source.isBrowser ? "YouTube in \(source.name)" : source.name)
                if let track = droplet.tracks[source]?.first {
                    Text(track.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: Spacing.small)
            Label(state.connection.title, systemImage: state.connection.symbol)
                .font(.callout).foregroundStyle(state.connection.color).fixedSize()
            Group {
                switch state {
                case .off: Button("Turn On") { droplet.settings.sources.insert(source) }
                case .closed: Button("Open") { Automation.launch(source.bundleID) }
                case .undecided: Button("Connect") { Task { await droplet.connect([source]) } }
                case .denied, .titlesOnly: Button("Fix…", action: droplet.allowControls)
                case .connected, .waiting, .unavailable, .missing: EmptyView()
                }
            }
            .quietButton()
        }
    }
}
