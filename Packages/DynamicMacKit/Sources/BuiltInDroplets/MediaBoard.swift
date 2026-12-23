import DesignSystem
import SwiftUI

/// The page for music and video: what plays now, and which players and browsers are connected.
public struct MediaBoard: View {
    private let droplet: MusicDroplet
    private let showOptions: () -> Void
    @State private var showsSetup = false

    public init(droplet: MusicDroplet, showOptions: @escaping () -> Void) {
        self.droplet = droplet
        self.showOptions = showOptions
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            droplet.makeView()
                .frame(maxHeight: droplet.track == nil ? 180 : 440)
                .padding(Spacing.large)
                .cardSurface(radius: Radius.widget)
                .frame(width: 320)
            ScrollView {
                VStack(spacing: Spacing.medium) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: Spacing.medium)], spacing: 12) {
                        ForEach(MediaSource.allCases) { source in
                            MediaCard(droplet: droplet, source: source, showsSetup: $showsSetup)
                                .frame(height: 138)
                        }
                    }
                    if showsSetup || droplet.asksForSetup {
                        Form { ChromeSetup(droplet: droplet) }
                            .formStyle(.grouped).scrollContentBackground(.hidden).frame(height: 420)
                            .cardSurface(radius: Radius.widget)
                    }
                    Text(
                        "macOS gives apps no general way to see what other apps play. DynamicMac asks each player here by itself, and shows only what it answered."
                    )
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    Button("More Options", action: showOptions).quietButton()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .scrollIndicators(.never)
        }
        .whileVisible { await droplet.watch(isWatched: true) }
        .onDisappear { droplet.asksForSetup = false }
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
        case .waiting: .off("Waiting for a page")
        case .titlesOnly: .problem("Title only")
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

private struct MediaCard: View {
    let droplet: MusicDroplet
    let source: MediaSource
    @Binding var showsSetup: Bool

    var body: some View {
        let state = droplet.state(of: source)
        ConnectionCard(name: name, state: state.connection, detail: detail(state)) {
            switch state {
            case .off: Button("Turn On") { droplet.settings.sources.insert(source) }
            case .closed: Button("Open") { Automation.launch(source.bundleID) }
            case .undecided: Button("Connect") { Task { await droplet.connect([source]) } }
            case .denied: Button("Allow…", action: Automation.openPrivacySettings)
            case .titlesOnly:
                Button("Set Up Controls") {
                    if source == .chrome { showsSetup = true } else { droplet.showSetting(of: source) }
                }
            case .waiting where source == .chrome && droplet.settings.extensionVersion == nil:
                Button("Set Up Controls") { showsSetup = true }
            case .connected, .waiting, .unavailable, .missing: EmptyView()
            }
        }
    }

    private var name: String { source.isBrowser ? "YouTube in \(source.name)" : source.name }

    private func detail(_ state: MediaState) -> String {
        if let track = droplet.tracks[source]?.first {
            return "\(track.isPlaying ? "Playing" : track.isControllable ? "Paused" : "Open"): \(track.title)"
        }
        return switch state {
        case .unavailable: "This version cannot control other apps."
        case .missing: "It is not on this Mac."
        case .off: "It is not asked for anything."
        case .closed: "It is asked once it is open."
        case .undecided: "macOS asks you once whether DynamicMac may talk to it."
        case .denied: "Turn on \(source.name) for DynamicMac in System Settings, under Automation."
        case .connected: source.isBrowser ? "Title, picture, pause, skip and seek." : "Nothing is playing."
        case .waiting: "Open a video on YouTube or a song on YouTube Music."
        case .titlesOnly: "The controls are not set up yet."
        }
    }
}
