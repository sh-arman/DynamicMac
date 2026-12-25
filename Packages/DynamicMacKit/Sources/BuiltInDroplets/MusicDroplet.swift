import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import PlatformKit
import SwiftUI

public typealias MusicSettings = PreferenceStore<MusicPreferences>

public nonisolated struct MusicPreferences: Preferences {
    var sources = Set(MediaSource.allCases)
    var skippedSites: Set<MediaSite> = []
    var showsBesideNotch = true
    var keepsCard = false
    var showsArtwork = true
    /// Whether the pictures of videos come from YouTube, which then knows which video it is.
    public var loadsVideoPictures = true
    /// The version of the extension that has answered from Chrome, or `nil` while none has.
    var extensionVersion: String?
    /// Where Chrome looks for its helper, which is this app.
    var helperPath: String?

    public init() {}

    /// A new start for what is a matter of taste. The extension stays set up.
    public var restored: MusicPreferences {
        var values = MusicPreferences()
        (values.extensionVersion, values.helperPath) = (extensionVersion, helperPath)
        return values
    }

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case sources = "mediaSources"
        case skippedSites = "mediaSkippedSites"
        case showsBesideNotch = "mediaBesideNotch"
        case keepsCard = "mediaKeepsCard"
        case showsArtwork = "mediaArtwork"
        case loadsVideoPictures = "mediaVideoPictures"
        case extensionVersion = "mediaChromeVersion"
        case helperPath = "mediaChromeHelper"
    }
}

@Observable
public final class MusicDroplet: Droplet {
    struct Guide: Equatable {
        let browser: MediaSource
        let id = UUID()
    }

    public let info = DropletInfo(
        id: "music", name: "Now Playing", symbol: "music.note",
        summary: "Music, Spotify, and YouTube in Safari and Chrome.", placement: .widget, units: 3)

    public let settings: MusicSettings
    let chrome: ChromeLink
    private(set) var source: MediaSource?
    private(set) var track: MediaSource.Track?
    private(set) var artwork: NSImage? { didSet { if artwork !== oldValue { glow = artwork?.glow } } }
    /// The colors of the cover, for the background of the card.
    private(set) var glow: NSImage?
    /// What each source has open, what plays first.
    private(set) var tracks: [MediaSource: [MediaSource.Track]] = [:]
    /// When the positions in `tracks` were true.
    private(set) var positionsAt: Date?
    @ObservationIgnored private var checkedAt: Date?
    private(set) var access: [MediaSource: Automation.Access] = [:]
    /// The user looks at the tab that plays, so a button that shows it would do nothing.
    private(set) var isInView = false
    /// The browser whose setting for the controls the user is looking for.
    private(set) var guide: Guide?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var videoTask: Task<Void, Never>?
    /// Ends the pause between two looks when an app starts or stops its sound.
    @ObservationIgnored private let waker = Waker()
    @ObservationIgnored private lazy var sound = SoundWatch(
        prefixes: Self.available.flatMap(\.soundProcesses)
    ) { [weak self] in self?.waker.wake() }
    @ObservationIgnored private var isRefreshing = false
    /// A pause in Chrome was seen, so its open sound means nothing until then.
    @ObservationIgnored private var isPausedUntil = Date.distantPast
    /// Paused from the island, so the button to go on stays for a while.
    @ObservationIgnored private var keepsPausedUntil = Date.distantPast
    /// How many open widgets and pages refresh this themselves, and how many of them also show what is paused.
    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var closeWatchers = 0
    @ObservationIgnored private var pace = Pace.full
    /// A video has no picture until its first frame is there, so an empty answer is asked for again.
    @ObservationIgnored private var artworkTries = 0

    /// The sources this build may control.
    static let available = MediaSource.allCases.filter { Automation.permittedApps.contains($0.bundleID) }

    @ObservationIgnored private let present: (IslandNotice) -> Void
    @ObservationIgnored private let closeIsland: () -> Void
    @ObservationIgnored private let openPermissions: () -> Void
    @ObservationIgnored private let loadPicture: VideoPicture.Load
    @ObservationIgnored private var pageTask: Task<Void, Never>?

    /// - Parameter chromeSocket: Where Chrome's helper finds this app.
    public convenience init(
        defaults: UserDefaults, chromeSocket: URL? = nil, closeIsland: @escaping () -> Void = {},
        openPermissions: @escaping () -> Void = {}, present: @escaping (IslandNotice) -> Void = { _ in }
    ) {
        self.init(
            defaults: defaults, chromeSocket: chromeSocket, closeIsland: closeIsland, openPermissions: openPermissions,
            loadPicture: VideoPicture.online, present: present)
    }

    init(
        defaults: UserDefaults, chromeSocket: URL?, closeIsland: @escaping () -> Void,
        openPermissions: @escaping () -> Void, loadPicture: @escaping VideoPicture.Load,
        present: @escaping (IslandNotice) -> Void
    ) {
        settings = MusicSettings(defaults: defaults)
        self.closeIsland = closeIsland
        self.openPermissions = openPermissions
        self.loadPicture = loadPicture
        self.present = present
        chrome = ChromeLink(address: chromeSocket)
        chrome.onChange = { [weak self] in self?.pageChanged() }
    }

    public var status: CompactStatus? {
        guard settings.showsBesideNotch, let track, track.isPlaying else { return nil }
        return CompactStatus(
            symbol: "music.note", text: track.title, tint: source?.tint ?? .pink, artwork: artwork, isPlaying: true,
            importance: 1)
    }

    public var hasContent: Bool {
        settings.keepsCard || track != nil || (!undecided.isEmpty && !access.values.contains(.granted))
    }

    public func start() {
        guard task == nil, !Self.available.isEmpty else { return }
        // Only for those who set up the extension while the app still offered it.
        if settings.helperPath != nil { chrome.start() }
        let hearsSound = sound.start()
        // The open widget refreshes itself, and faster.
        task = Task { [weak self] in
            while !Task.isCancelled {
                if let self, watchers == 0 { await refresh() }
                guard let waker = self?.waker else { return }
                let pause = self?.pause(hearsSound: hearsSound) ?? 15
                await waker.sleep(for: .seconds(pause), tolerance: .seconds(pause / 5))
            }
        }
    }

    /// While nothing plays, sound ends the pause. A silent video, or music on another speaker, waits for its end.
    private func pause(hearsSound: Bool) -> Double {
        track == nil && hearsSound ? pace.pick(15, easy: 30, saving: 60) : pace.pick(4, easy: 5, saving: 10)
    }

    /// Sees a pause in Chrome at once, instead of at the next look or when Chrome closes its sound. It ends a minute
    /// after the last video.
    private func watchVideo() async {
        let chrome = MediaSource.chrome
        var (wasHeld, lastSeen) = (false, Date.distantPast)
        while !Task.isCancelled {
            if source == chrome { lastSeen = .now }
            guard lastSeen.timeIntervalSinceNow > -60, !self.chrome.isConnected else { break }
            let isHeld = VideoLock.isHeld(by: chrome.bundleID)
            if isHeld != wasHeld {
                wasHeld = isHeld
                if isHeld { isPausedUntil = .distantPast } else { await videoStopped() }
                while isRefreshing, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
                await refresh()
            }
            try? await Task.sleep(for: .milliseconds(pace == .saving ? 1000 : 500), tolerance: .milliseconds(150))
        }
        if !Task.isCancelled { videoTask = nil }
    }

    /// A page has news. The title of a new video arrives a moment after the video.
    private func pageChanged() {
        if let version = chrome.version {
            // It could only connect because Chrome knows where this app is.
            (settings.extensionVersion, settings.helperPath) = (version, ChromeHelper.path)
        }
        let isPause = chrome.tracks(on: sites).contains { !$0.isPlaying && $0.title == track?.title }
        pageTask?.cancel()
        pageTask = Task { [weak self] in
            if !isPause { try? await Task.sleep(for: .milliseconds(600)) }
            while self?.isRefreshing == true, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    /// The video was paused, or it is only out of sight. It is a pause if the user still has the tab in front.
    private func videoStopped() async {
        guard let track, source == .chrome, !track.isControllable else { return }
        // Between two videos it also stops for a moment.
        try? await Task.sleep(for: .milliseconds(300))
        guard !VideoLock.isHeld(by: MediaSource.chrome.bundleID) else { return }
        let tabs = await MediaSource.chrome.tracks(on: sites, last: [], isWatched: true)
        guard tabs.contains(where: { $0.title == track.title && MediaSource.chrome.isInView($0) }) else { return }
        isPausedUntil = .now.addingTimeInterval(12)
    }

    private var sites: [MediaSite] { MediaSite.allCases.filter { !settings.skippedSites.contains($0) } }

    public func stop() {
        task?.cancel()
        videoTask?.cancel()
        pageTask?.cancel()
        chrome.stop()
        sound.stop()
        (task, videoTask) = (nil, nil)
        (source, track, artwork, guide) = (nil, nil, nil, nil)
        (checkedAt, positionsAt) = (nil, nil)
        tracks = [:]
    }

    public func setAwake(_ isAwake: Bool) {
        if isAwake {
            start()
        } else {
            task?.cancel()
            videoTask?.cancel()
            sound.stop()
            (task, videoTask) = (nil, nil)
        }
    }

    public func setPace(_ pace: Pace) { self.pace = pace }

    public func makeView() -> AnyView { AnyView(MusicWidget(info: info, droplet: self)) }

    /// Running apps the user has not decided about yet.
    var undecided: [MediaSource] {
        active.filter { access[$0] == .undecided && !($0 == .chrome && settings.extensionVersion != nil) }
    }

    /// Every running player and browser refuses to answer.
    var isDenied: Bool {
        let answers = active.compactMap { access[$0] }.filter { $0 != .notRunning }
        return !answers.isEmpty && answers.allSatisfy { $0 == .denied }
    }

    private var active: [MediaSource] { Self.available.filter(settings.sources.contains) }

    func connect(_ sources: [MediaSource]) async {
        for source in sources { access[source] = await Automation.access(to: source.bundleID, asking: true) }
        await refresh()
    }

    /// - Parameter isWatched: Whether the user looks at the settings, which also show what is paused.
    func refresh(isWatched: Bool = false) async {
        guard task != nil, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let sites = self.sites
        var tracks: [MediaSource: [MediaSource.Track]] = [:]
        for source in Self.available {
            guard Automation.isRunning(source.bundleID) else {
                if access[source] != .notRunning { access[source] = .notRunning }
                continue
            }
            if source == .chrome, chrome.isConnected {
                access[source] = .granted
                if settings.sources.contains(source) { tracks[source] = chrome.tracks(on: sites) }
                continue
            }
            let answer = await Automation.access(to: source.bundleID, asking: false)
            if access[source] != answer { access[source] = answer }
            guard answer == .granted, settings.sources.contains(source) else { continue }
            tracks[source] = await source.tracks(
                on: sites, last: self.tracks[source] ?? [], isWatched: isWatched || source == self.source,
                isPaused: source == .chrome && isPausedUntil > .now)
        }
        // It may have been turned off while an app was thinking.
        guard task != nil else { return }
        // Each change draws the card again, so a player that only went on changes nothing.
        if MediaSource.isAsExpected(tracks, after: self.tracks, since: positionsAt) {
            tracks = self.tracks
        } else {
            (self.tracks, positionsAt) = (tracks, .now)
        }
        // What already played when the app started is not news.
        let isFirstLook = checkedAt == nil
        checkedAt = .now
        let playing = Self.available.lazy.compactMap { source in
            tracks[source]?.first.map { (source: source, track: $0) }
        }.first(where: \.track.isPlaying)
        // What is paused is of no interest, unless it was paused here.
        let paused = source.flatMap { source in
            tracks[source]?.first { $0.title == track?.title }.map { (source: source, track: $0) }
        }
        let current = playing ?? (keepsPausedUntil > .now ? paused : nil)
        let isNew = current?.track.title != track?.title || current?.source != source
        if source != current?.source { source = current?.source }
        if source == .chrome, videoTask == nil, !chrome.isConnected {
            videoTask = Task { [weak self] in await self?.watchVideo() }
        }
        if track != current?.track { track = current?.track }
        let isInView = current.map { $0.source.isInView($0.track) } ?? false
        if self.isInView != isInView { self.isInView = isInView }
        if let browser = guide?.browser, tracks[browser]?.contains(where: \.isControllable) == true { finishGuide() }
        if isNew { (artwork, artworkTries) = (nil, 0) }
        let canHavePicture = current.map { $0.track.isControllable || $0.track.video != nil } ?? false
        guard let current, isNew || artwork == nil && canHavePicture && artworkTries < 4 else { return }
        if settings.showsArtwork {
            artworkTries += 1
            let image = await picture(of: current.track, in: current.source)
            guard task != nil else { return }
            artwork = image
        }
        guard isNew, !isFirstLook, current.track.isPlaying else { return }
        let (source, track, artwork) = (current.source, current.track, artwork)
        present(
            IslandNotice(kind: .song, duration: .milliseconds(2500)) {
                AnyView(TrackNotice(source: source, track: track, artwork: artwork))
            })
    }

    private func picture(of track: MediaSource.Track, in source: MediaSource) async -> NSImage? {
        if settings.loadsVideoPictures, let video = track.video, let data = await loadPicture(video),
            let image = MediaSource.smallImage(data)
        {
            return image
        }
        if let page = track.page { return await chrome.artwork(of: page) }
        return await source.artwork(of: track)
    }

    /// The switch for the pictures was used, so the one on show is chosen again.
    func renewPicture() async {
        (artwork, artworkTries) = (nil, 0)
        await refresh(isWatched: true)
    }

    /// Keeps an open widget current. A new track would change the layout while the island opens, so the first look
    /// waits. A silent player is asked less often. Several watchers share the looks.
    func watch(isWatched: Bool = false) async {
        watchers += 1
        closeWatchers += isWatched ? 1 : 0
        defer {
            watchers -= 1
            closeWatchers -= isWatched ? 1 : 0
        }
        try? await Task.sleep(for: .milliseconds(600))
        if isWatched, !Task.isCancelled { await refresh(isWatched: true) }
        while !Task.isCancelled {
            let pause = (track?.isPlaying == true ? 2.0 : 5) * (pace == .saving ? 2 : 1)
            if Self.isDue(checkedAt, after: pause) { await refresh(isWatched: closeWatchers > 0) }
            try? await Task.sleep(for: .seconds(pause), tolerance: .seconds(pause / 10))
        }
    }

    /// Whether nobody has looked for most of this time.
    static func isDue(_ checkedAt: Date?, after pause: Double, now: Date = .now) -> Bool {
        checkedAt.map { now.timeIntervalSince($0) > pause * 0.75 } ?? true
    }

    func send(_ command: MediaSource.Command) {
        guard let source, let track else { return }
        // The next song may take a moment to start.
        if case .playPause = command, track.isPlaying {
            keepsPausedUntil = .now.addingTimeInterval(120)
        } else if case .volume = command {
            // Says nothing about what plays.
        } else {
            keepsPausedUntil = max(keepsPausedUntil, .now.addingTimeInterval(10))
        }
        Task {
            if let page = track.page { chrome.send(command, to: page) } else { await source.send(command, to: track) }
            try? await Task.sleep(for: .milliseconds(250))
            await refresh()
        }
    }

    /// Opens the player, or the tab that plays.
    func show() {
        guard let source, let track else { return }
        closeIsland()
        if let page = track.page {
            chrome.show(page)
            Automation.launch(source.bundleID)
        } else {
            Task { await source.show(track) }
        }
    }

    /// Leads to the page with every permission, where the missing one says what it needs.
    func allowControls() {
        closeIsland()
        openPermissions()
    }

    /// Brings the browser forward and says where its setting is. No app can open that menu item without the
    /// Accessibility permission, and only the user turns it on. The controls appear as soon as it is on.
    func showSetting(of browser: MediaSource) {
        closeIsland()
        Automation.launch(browser.bundleID)
        // A second click starts over, in case the first note is gone.
        let guide = Guide(browser: browser)
        self.guide = guide
        present(
            IslandNotice(
                duration: .seconds(600), priority: .urgent, isDone: { [weak self] in self?.guide != guide }
            ) { [weak self] in
                self.map { AnyView(ControlsGuide(browser: browser, droplet: $0)) } ?? AnyView(EmptyView())
            })
    }

    func stopGuide() { guide = nil }

    private func finishGuide() {
        guide = nil
        present(
            IslandNotice(duration: .seconds(4), priority: .urgent) {
                AnyView(
                    Label("Pause and skip work from here now.", systemImage: "checkmark.circle.fill")
                        .font(.headline))
            })
    }
}

private struct Cover: View {
    @Environment(\.look) private var look
    let artwork: NSImage?
    let source: MediaSource

    var body: some View {
        Group {
            if let artwork {
                Artwork(artwork, cornerRadius: look.radius(Radius.card))
            } else {
                AppIcon(bundleID: source.bundleID).padding(Spacing.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.primary.opacity(0.08))
                    .rounded(Radius.card)
            }
        }
        // Pictures of videos are wide.
        .aspectRatio(
            artwork.map { $0.size.width > $0.size.height * 1.3 ? 16.0 / 9 : 1 } ?? 1, contentMode: .fit
        )
        .accessibilityHidden(true)
    }
}

private struct TrackNotice: View {
    let source: MediaSource
    let track: MediaSource.Track
    let artwork: NSImage?

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Cover(artwork: artwork, source: source).frame(height: 48)
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(track.title).font(.headline).lineLimit(1)
                Text(track.artist.isEmpty ? source.name : track.artist)
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            PlayingBars(isPlaying: true, color: source.tint).frame(width: 22, height: 18)
        }
    }
}

/// Shows each click as a step, and stays beside the menu bar until the setting is on.
struct ControlsGuide: View {
    let browser: MediaSource
    let droplet: MusicDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            HStack(spacing: Spacing.snug) {
                AppIcon(bundleID: browser.bundleID).frame(width: 18, height: 18).accessibilityHidden(true)
                Text(browser.controlsPlace).font(.callout).foregroundStyle(.secondary)
                step(1, browser == .chrome ? "View" : "Settings")
                step(2, "Developer")
                Spacer(minLength: 0)
                IconButton("Close", symbol: "xmark") { droplet.stopGuide() }
            }
            step(3, "Allow JavaScript from Apple Events")
        }
        .fixedSize(horizontal: false, vertical: true)
        .whileVisible { await droplet.watch(isWatched: true) }
    }

    /// The words are those of the menu, so they must never be shortened.
    private func step(_ number: Int, _ name: String) -> some View {
        Label(name, systemImage: "\(number).circle.fill")
            .labelStyle(.titleAndIcon)
            .font(.callout.weight(.semibold))
            .fixedSize()
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, 3)
            .background(.primary.opacity(0.14), in: .capsule)
    }
}

#if MEASURE
    extension MusicDroplet {
        /// A made-up song, so that the cost of a player can be measured without playing anything.
        public func pretendToPlay(cover: Data) {
            stop()
            (source, artwork, positionsAt) = (.music, NSImage(data: cover), .now)
            track = MediaSource.Track(
                title: "A sample title that is long enough to move along", artist: "Sample", duration: 3600,
                position: 0,
                isPlaying: true)
        }
    }
#endif

private struct MusicWidget: View {
    @Environment(\.look) private var look
    let info: DropletInfo
    let droplet: MusicDroplet

    var body: some View {
        Group {
            if let track = droplet.track, let source = droplet.source {
                Player(
                    track: track, source: source, artwork: droplet.artwork, checkedAt: droplet.positionsAt,
                    send: droplet.send, show: droplet.show
                ) { droplet.allowControls() }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    WidgetHeader(info: info)
                    idle.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The cover gives the whole card its color.
        .background {
            if let glow = droplet.glow {
                Color.clear
                    .overlay { Image(nsImage: glow).resizable().interpolation(.high).scaledToFill().opacity(0.5) }
                    .clipShape(.rect(cornerRadius: look.radius(Radius.widget), style: .continuous))
                    .padding(-Spacing.card)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .whileVisible { await droplet.watch() }
    }

    private var idle: some View {
        let undecided = droplet.undecided
        return HStack(spacing: Spacing.medium) {
            Image(systemName: "music.note")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.pink)
                .frame(width: 52, height: 52)
                .background(
                    .pink.opacity(0.18), in: .rect(cornerRadius: look.radius(Radius.widget), style: .continuous)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.small) {
                if MusicDroplet.available.isEmpty {
                    message("Not available in this version")
                } else if !undecided.isEmpty {
                    message("Show what plays in \(undecided.map(\.name).formatted(.list(type: .and)))")
                    Button("Connect") { Task { await droplet.connect(undecided) } }.quietButton()
                } else if droplet.isDenied {
                    message("DynamicMac may not see what plays")
                    Button("Allow…", action: droplet.allowControls).quietButton()
                } else {
                    message("Nothing is playing")
                    HStack(spacing: Spacing.small) {
                        ForEach(MusicDroplet.available.filter { !$0.isBrowser && Automation.isInstalled($0.bundleID) })
                        {
                            source in
                            Button {
                                Automation.launch(source.bundleID)
                            } label: {
                                AppIcon(bundleID: source.bundleID).frame(width: 30, height: 30).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .help("Open \(source.name)")
                            .accessibilityLabel("Open \(source.name)")
                        }
                    }
                }
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// What plays: the picture, the title that scrolls when it is long, the time, and the buttons. What the player does
/// not tell is left out.
struct Player: View {
    let track: MediaSource.Track
    let source: MediaSource
    let artwork: NSImage?
    let checkedAt: Date?
    let send: (MediaSource.Command) -> Void
    let show: () -> Void
    let allowControls: () -> Void
    @State private var openedAt = Date.now

    var body: some View {
        VStack(spacing: Spacing.small) {
            Button(action: show) { header.contentShape(.rect) }
                .buttonStyle(.plain)
                .help("Show in \(source.name)")
                .accessibilityHint("Shows it in \(source.name)")
            if track.isControllable {
                if track.duration > 0 { Detached { time }.frame(height: 16) }
                controls
                if let volume = track.volume {
                    ViewThatFits(in: .vertical) {
                        volumeBar(volume)
                        Color.clear.frame(height: 0)
                    }
                }
            } else {
                HStack(spacing: Spacing.snug) {
                    Button("Show in \(source.name)", action: show)
                    Button("Turn On Controls…", action: allowControls)
                }
                .quietButton()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var header: some View {
        HStack(spacing: Spacing.small) {
            Cover(artwork: artwork, source: source).frame(height: 46)
            VStack(alignment: .leading, spacing: 1) {
                ScrollingText(track.title, isMoving: track.isPlaying)
                Text(track.artist.isEmpty ? source.name : track.artist)
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PlayingBars(isPlaying: track.isPlaying, color: source.tint).frame(width: 18, height: 14)
        }
    }

    /// The players are asked every few seconds. In between, the clock moves the position on.
    private var time: some View {
        TimelineView(.periodic(from: openedAt, by: track.isPlaying ? 1 : 3600)) { context in
            let position = track.position(at: context.date, checkedAt: checkedAt)
            HStack(spacing: Spacing.small) {
                clock(TimerDroplet.format(position))
                SeekBar(position: position, duration: track.duration) { send(.seek($0)) }
                clock("−" + TimerDroplet.format(max(track.duration - position, 0)))
            }
        }
    }

    private func clock(_ text: String) -> some View {
        Text(text).font(.caption.monospacedDigit()).foregroundStyle(.secondary).fixedSize()
    }

    private var controls: some View {
        HStack(spacing: Spacing.large) {
            PlayerButton("Previous", symbol: "backward.fill", size: 16) { send(.previous) }
            PlayerButton(track.isPlaying ? "Pause" : "Play", symbol: track.isPlaying ? "pause.fill" : "play.fill") {
                send(.playPause)
            }
            PlayerButton("Next", symbol: "forward.fill", size: 16) { send(.next) }
        }
        .frame(maxWidth: .infinity)
    }

    private func volumeBar(_ volume: Double) -> some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: "speaker.fill").accessibilityHidden(true)
            SeekBar(position: volume, duration: 1, isVolume: true) { send(.volume($0)) }
            Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

private struct PlayerButton: View {
    private let title: String
    private let symbol: String
    private let size: CGFloat
    private let action: () -> Void
    @State private var isHovered = false

    init(_ title: String, symbol: String, size: CGFloat = 24, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 38, height: 30)
                .background(.primary.opacity(isHovered ? 0.12 : 0), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Shows the position, or the volume from 0 to 1, and jumps where the user clicks or drags.
private struct SeekBar: View {
    let position: Double
    let duration: Double
    var isVolume = false
    let seek: (Double) -> Void
    @State private var dragged: Double?

    var body: some View {
        GeometryReader { proxy in
            let progress = dragged ?? min(max(position / max(duration, 1), 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.15))
                Capsule().fill(.primary.opacity(0.85)).frame(width: proxy.size.width * progress)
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
        .accessibilityLabel(isVolume ? "Volume" : "Position")
        .accessibilityValue(isVolume ? SystemDroplet.percent(position) : TimerDroplet.format(position))
        .accessibilityAdjustableAction { direction in
            let step = isVolume ? 0.1 : 10
            seek(min(max(position + (direction == .increment ? step : -step), 0), duration))
        }
    }
}

extension NSImage {
    /// So few pixels that they run into each other when drawn large. A real blur would be worked out again each time
    /// something in the window moves.
    fileprivate var glow: NSImage? {
        let side = 8
        guard let image = cgImage(forProposedRect: nil, context: nil, hints: nil),
            let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: side, height: side)) }
    }
}

extension MediaSource {
    var tint: Color {
        switch self {
        case .music: .pink
        case .spotify: .green
        case .safari, .chrome: .red
        }
    }

    /// Where the setting is that lets other apps use the player of a page.
    var controlsPlace: String { self == .chrome ? "Menu bar:" : "Safari menu:" }
}

extension MediaSource {
    /// Whether the players only went on since the last look, give or take a second.
    static func isAsExpected(
        _ new: [MediaSource: [Track]], after old: [MediaSource: [Track]], since date: Date?, now: Date = .now
    ) -> Bool {
        new.keys == old.keys
            && new.allSatisfy { source, tracks in
                let before = old[source] ?? []
                return tracks.count == before.count
                    && zip(tracks, before).allSatisfy { new, old in
                        var same = old
                        same.position = new.position
                        return same == new && abs(old.position(at: now, checkedAt: date) - new.position) < 1
                    }
            }
    }
}

extension MediaSource.Track {
    /// Where it is now, if it has gone on playing since the player was asked.
    func position(at date: Date, checkedAt: Date?) -> Double {
        guard isPlaying, let checkedAt else { return position }
        let now = position + max(date.timeIntervalSince(checkedAt), 0)
        return duration > 0 ? min(now, duration) : now
    }
}
