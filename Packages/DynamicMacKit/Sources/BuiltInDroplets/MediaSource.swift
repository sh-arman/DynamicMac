import AppKit
import ImageIO

/// A website the browsers are searched for.
public nonisolated enum MediaSite: String, CaseIterable, Codable, Identifiable, Sendable {
    case youTube, youTubeMusic

    public var id: String { rawValue }
    var name: String { self == .youTube ? "YouTube" : "YouTube Music" }
    /// How the address of a page with a player starts.
    var addresses: [String] {
        switch self {
        case .youTube: ["watch", "shorts/", "live/"].map { "https://www.youtube.com/\($0)" }
        case .youTubeMusic: ["https://music.youtube.com/"]
        }
    }
}

/// An app that plays music or video.
public nonisolated enum MediaSource: String, CaseIterable, Codable, Identifiable, Sendable {
    case music, spotify, safari, chrome

    public var id: String { rawValue }

    var bundleID: String {
        switch self {
        case .music: "com.apple.Music"
        case .spotify: "com.spotify.client"
        case .safari: "com.apple.Safari"
        case .chrome: "com.google.Chrome"
        }
    }

    var name: String {
        switch self {
        case .music: "Music"
        case .spotify: "Spotify"
        case .safari: "Safari"
        case .chrome: "Chrome"
        }
    }

    var isBrowser: Bool { self == .safari || self == .chrome }

    /// The processes that play the sound of a browser. Safari leaves that to WebKit, which other apps use too.
    var soundProcesses: [String] { self == .safari ? ["com.apple.WebKit.GPU"] : [bundleID] }

    struct Track: Equatable {
        var title: String
        var artist: String
        var duration: Double
        var position: Double
        var isPlaying: Bool
        /// From 0 to 1, where the player tells it.
        var volume: Double?
        /// Where a browser plays it.
        var tab: Tab?
        var site: MediaSite?
        /// The ID YouTube gave the video, which leads to its picture.
        var video: String?
        /// `false` when the browser shows only the title of the page.
        var isControllable = true
        /// Whether this tab is the one its window shows, and the window is not minimized.
        var isInFront = false
    }

    struct Tab: Equatable {
        let window: Int
        let index: Int
    }

    enum Command {
        case playPause, next, previous
        case seek(Double)
        case volume(Double)
    }
}

@MainActor extension MediaSource {
    /// What is open, and what plays first. A silent browser is asked for its tabs only when `isWatched`, because
    /// that is the most work this module does.
    /// - Parameter isPaused: The video was just paused, although the browser still has its sound open.
    func tracks(on sites: [MediaSite], last: [Track], isWatched: Bool, isPaused: Bool = false) async -> [Track] {
        guard isBrowser else { return await playerTrack().map { [$0] } ?? [] }
        // A video without sound still keeps the display awake.
        let hasSound =
            isPaused
            ? false
            : self == .chrome && VideoLock.isHeld(by: bundleID) ? true : SoundOutput.isActive(in: soundProcesses)
        if hasSound == false, !isWatched { return [] }
        return Self.sorted(
            await browserTracks(on: sites, playing: last.first(where: \.isPlaying)?.tab), last: last,
            hasSound: hasSound ?? false)
    }

    /// Whether it plays something, as far as macOS tells without asking the app. WebKit also plays for other apps.
    var isAudible: Bool {
        Automation.isRunning(bundleID)
            && (self == .chrome && VideoLock.isHeld(by: bundleID) || SoundOutput.isActive(in: soundProcesses) == true)
    }

    /// A page that only shows its title does not say whether it plays. Then the sound of the browser tells that
    /// something plays, and it is most likely the page the user just opened, or else the one that played before.
    static func sorted(_ tracks: [Track], last: [Track], hasSound: Bool) -> [Track] {
        var tracks = tracks
        if hasSound, !tracks.contains(where: \.isPlaying) {
            let silent = tracks.indices.filter { !tracks[$0].isControllable }
            let known = Set(last.map(\.title))
            let before = last.first { $0.isPlaying && !$0.isControllable }?.title
            let playing =
                silent.first { tracks[$0].isInFront && !known.contains(tracks[$0].title) }
                ?? silent.first { tracks[$0].title == before } ?? silent.first { tracks[$0].isInFront } ?? silent.first
            if let playing { tracks[playing].isPlaying = true }
        }
        return tracks.filter(\.isPlaying) + tracks.filter { !$0.isPlaying && $0.isControllable }
            + tracks.filter { !$0.isPlaying && !$0.isControllable }
    }

    /// Whether the user looks at this tab already.
    func isInView(_ track: Track) -> Bool {
        track.isInFront && track.tab?.window == 1
            && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID
    }

    /// Brings what plays to the front. This works without the browser setting the controls need.
    func show(_ track: Track) async {
        // Opening an app that runs brings it forward, also from another space.
        defer { Automation.launch(bundleID) }
        guard let tab = track.tab else { return }
        let select =
            self == .chrome
            ? "set active tab index of window \(tab.window) to \(tab.index)"
            : "set current tab of window \(tab.window) to tab \(tab.index) of window \(tab.window)"
        _ = await Automation.run(
            """
            try
                if (URL of tab \(tab.index) of window \(tab.window)) contains ".youtube.com/" then
                    \(select)
                    set \(minimized) of window \(tab.window) to false
                    set index of window \(tab.window) to 1
                end if
            end try
            """, in: bundleID)
    }

    func send(_ command: Command, to track: Track) async {
        if let tab = track.tab {
            _ = await runInPage(Self.pageScript(for: command), tab: tab)
            return
        }
        let script =
            switch command {
            case .playPause: "playpause"
            case .next: "next track"
            case .previous: "previous track"
            case .seek(let seconds): "set player position to \(Int(seconds))"
            case .volume(let volume): "set sound volume to \(Int(volume * 100))"
            }
        _ = await Automation.run(script, in: bundleID)
    }

    /// Spotify only offers a web address, and this app loads no pictures but those of videos.
    func artwork(of track: Track) async -> NSImage? {
        if let tab = track.tab {
            guard track.isControllable, let address = await runInPage(Self.frameScript, tab: tab)?.stringValue,
                address.count < 400_000, address.hasPrefix("data:image/jpeg;base64,"),
                let data = Data(base64Encoded: String(address.dropFirst("data:image/jpeg;base64,".count)))
            else { return nil }
            return NSImage(data: data)
        }
        guard self == .music else { return nil }
        return await Automation.run("return raw data of artwork 1 of current track", in: bundleID)?
            .data.flatMap(Self.smallImage)
    }

    /// Covers can have thousands of pixels, and at full size one of them takes more memory than the whole island.
    static func smallImage(_ data: Data) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 600,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }

    // MARK: Music and Spotify

    private func playerTrack() async -> Track? {
        let result = await Automation.run(
            """
            if player state is stopped then return {}
            return {name of current track, artist of current track, duration of current track, player position, ¬
                player state is playing, sound volume}
            """, in: bundleID)
        guard let values = result?.items, values.count == 6 else { return nil }
        // Spotify reports milliseconds, Music reports seconds.
        return Track(
            title: values[0].stringValue ?? "", artist: values[1].stringValue ?? "",
            duration: values[2].doubleValue * (self == .spotify ? 0.001 : 1), position: values[3].doubleValue,
            isPlaying: values[4].booleanValue, volume: min(max(values[5].doubleValue / 100, 0), 1))
    }

    // MARK: YouTube in a browser

    private var minimized: String { self == .chrome ? "minimized" : "miniaturized" }

    /// Reads the addresses of the open tabs and looks inside YouTube pages only. Private Chrome windows are skipped.
    /// Safari does not say which windows are private.
    ///
    /// A page that loads, or a tab the browser put to sleep, may not answer. After the first one, only the tabs in
    /// front and the one that played are asked, so that a forgotten tab does not hold up the one that plays.
    private func browserTracks(on sites: [MediaSite], playing: Tab?) async -> [Track] {
        guard !sites.isEmpty else { return [] }
        let isWanted = sites.flatMap(\.addresses).map { "tabAddress starts with \"\($0)\"" }.joined(separator: " or ")
        let front = self == .chrome ? "active tab index of window w" : "index of current tab of window w"
        let title = self == .chrome ? "title" : "name"
        let isPrivate = self == .chrome ? "mode of window w is \"incognito\"" : "false"
        let isLast = playing.map { "or (w is \($0.window) and t is \($0.index))" } ?? ""
        let result = await Automation.run(
            """
            set foundTabs to {}
            set isSlow to false
            repeat with w from 1 to count windows
                try
                    if not (\(isPrivate)) then
                        set tabAddresses to URL of tabs of window w
                        set frontTab to \(front)
                        if \(minimized) of window w then set frontTab to 0
                        repeat with t from 1 to count tabAddresses
                            set tabAddress to (item t of tabAddresses) as text
                            if \(isWanted) then
                                set pageReply to ""
                                if not isSlow or t is frontTab \(isLast) then
                                    try
                                        with timeout of 1 second
                                            set pageReply to \(scriptCall(Self.readScript, window: "w", tab: "t"))
                                        end timeout
                                    on error number problem
                                        if problem is -1712 then set isSlow to true
                                    end try
                                end if
                                set end of foundTabs to {w, t, \(title) of tab t of window w, pageReply, ¬
                                    tabAddress starts with "https://music.youtube.com/", t is frontTab, tabAddress}
                            end if
                        end repeat
                    end if
                end try
            end repeat
            return foundTabs
            """, in: bundleID)
        return result?.items.compactMap(Self.browserTrack) ?? []
    }

    private static func browserTrack(_ row: ScriptValue) -> Track? {
        let values = row.items
        guard values.count == 7 else { return nil }
        let tab = Tab(window: values[0].intValue, index: values[1].intValue)
        var track = pageTrack(reply: values[3].stringValue ?? "", pageTitle: values[2].stringValue ?? "", tab: tab)
        track?.site = values[4].booleanValue ? .youTubeMusic : .youTube
        track?.isInFront = values[5].booleanValue
        track?.video = VideoPicture.id(in: values[6].stringValue ?? "")
        return track
    }

    private struct PageReply: Decodable {
        let title: String
        let artist: String
        let duration: Double?
        let position: Double?
        let playing: Bool
        let volume: Double?
    }

    /// An empty reply means that the browser does not let other apps run JavaScript.
    static func pageTrack(reply: String, pageTitle: String, tab: Tab) -> Track? {
        guard reply != "none" else { return nil }
        if let page = try? JSONDecoder().decode(PageReply.self, from: Data(reply.utf8)) {
            return Track(
                title: String(page.title.prefix(200)), artist: String(page.artist.prefix(200)),
                duration: seconds(page.duration), position: seconds(page.position), isPlaying: page.playing,
                volume: volume(page.volume), tab: tab)
        }
        let title = pageTitle.replacing(#/^\(\d+\)\s*/#, with: "")
            .replacing(#/ - YouTube( Music)?$/#, with: "")
        guard !title.isEmpty, !title.hasPrefix("YouTube") else { return nil }
        return Track(
            title: String(title.prefix(200)), artist: "YouTube", duration: 0, position: 0, isPlaying: false, tab: tab,
            isControllable: false)
    }

    /// A page can report anything, and a huge or missing number must not reach the arithmetic.
    static func seconds(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return min(max(value, 0), 1_000_000)
    }

    static func volume(_ value: Double?) -> Double? { value.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil } }

    private func scriptCall(_ script: String, window: String, tab: String) -> String {
        self == .chrome
            ? "(execute tab \(tab) of window \(window) javascript \"\(script)\")"
            : "(do JavaScript \"\(script)\" in tab \(tab) of window \(window))"
    }

    private func runInPage(_ script: String, tab: Tab) async -> ScriptValue? {
        await Automation.run(
            "return \(scriptCall(script, window: String(tab.window), tab: String(tab.index)))", in: bundleID)
    }

    // Tabs can move between two calls, so every script checks the page again. Single quotes only, because these
    // sit inside AppleScript strings.
    private static func page(_ body: String) -> String {
        "(() => { if (!/^(www|music)\\\\.youtube\\\\.com$/.test(location.hostname)) return 'none'; "
            + "const v = document.querySelector('video.html5-main-video') || document.querySelector('video'); "
            + "if (!v) return 'none'; \(body) })()"
    }

    private static let readScript = page(
        "if (!v.currentSrc) return 'none'; const m = navigator.mediaSession && navigator.mediaSession.metadata; "
            + "return JSON.stringify({ title: (m && m.title) || document.title.replace(/ - YouTube( Music)?$/, ''), "
            + "artist: (m && m.artist) || '', duration: v.duration, position: v.currentTime, "
            + "playing: !v.paused && !v.ended, volume: v.muted ? 0 : v.volume });")

    private static let frameScript = page(
        "try { const c = document.createElement('canvas'); c.width = 160; c.height = 160; "
            + "const s = Math.min(v.videoWidth, v.videoHeight); if (!s) return ''; c.getContext('2d').drawImage(v, "
            + "(v.videoWidth - s) / 2, (v.videoHeight - s) / 2, s, s, 0, 0, 160, 160); "
            + "return c.toDataURL('image/jpeg', 0.7); } catch (e) { return ''; }")

    private static func pageScript(for command: Command) -> String {
        switch command {
        case .playPause: page("if (v.paused) v.play(); else v.pause(); return '';")
        case .seek(let seconds): page("v.currentTime = \(Int(seconds)); return '';")
        case .volume(let volume):
            page("v.volume = \(min(max(volume, 0), 1)); v.muted = v.volume === 0; return '';")
        case .next:
            page(
                "const b = document.querySelector(location.hostname === 'music.youtube.com' "
                    + "? 'ytmusic-player-bar .next-button' : '.ytp-next-button'); if (b) b.click(); return '';")
        case .previous:
            // A single YouTube video has no previous one, so it starts over.
            page(
                "const b = document.querySelector(location.hostname === 'music.youtube.com' "
                    + "? 'ytmusic-player-bar .previous-button' : '.ytp-prev-button'); "
                    + "if (b && b.offsetParent) b.click(); else v.currentTime = 0; return '';")
        }
    }
}

/// The picture YouTube shows for a video. Asking for it tells YouTube which video it is, so the user can turn it off.
nonisolated enum VideoPicture {
    typealias Load = @Sendable (String) async -> Data?

    /// Only what looks like an ID, because it becomes part of an address.
    static func id(in page: String) -> String? {
        guard let page = URLComponents(string: page) else { return nil }
        let parts = page.path.split(separator: "/")
        let id =
            if ["shorts", "live"].contains(parts.first) { parts.dropFirst().first.map(String.init) } else {
                page.queryItems?.first { $0.name == "v" }?.value
            }
        return id.flatMap { $0.wholeMatch(of: #/[A-Za-z0-9_-]{11}/#) == nil ? nil : $0 }
    }

    static func address(of id: String) -> URL? { URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg") }

    private static let session = OnlineClient.makeSession(timeout: 10)

    static let online: Load = { id in
        guard let address = address(of: id), let (data, response) = try? await session.data(from: address),
            (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_000_000
        else { return nil }
        return data
    }
}
