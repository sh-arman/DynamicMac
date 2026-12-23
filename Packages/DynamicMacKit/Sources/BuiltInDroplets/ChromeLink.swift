import AppKit
import Observation
import PlatformKit

/// The DynamicMac extension in Chrome, which tells what the open YouTube pages play and presses their buttons.
/// Chrome starts a second copy of this app as its helper, and that copy only passes the messages on.
@Observable
public final class ChromeLink {
    nonisolated struct Page: Hashable, Sendable {
        let client: Int
        let id: Int
    }

    /// What a page says about itself. It can say anything, so the numbers and texts are limited.
    private struct Message: Decodable {
        struct State: Decodable {
            let title: String
            let artist: String
            let duration: Double
            let position: Double
            let playing: Bool
            let music: Bool
            /// Not in the first version of the extension.
            let volume: Double?
            /// Milliseconds since 1970.
            let at: Double
        }

        let type: String?
        let id: Int?
        let front: Bool?
        let state: State?
        let image: String?
        let version: String?
    }

    private struct Command: Encodable {
        let id: Int
        let action: String
        var value: Double?
    }

    nonisolated static let host = "io.github.sh_arman.dynamicmac"
    nonisolated static let origin = "chrome-extension://egbfdfllbicdcamchababfoifmkpaaoj/"
    static let folder = Bundle.module.url(forResource: "ChromeExtension", withExtension: nil)
    public nonisolated static let socket = URL.temporaryDirectory.appending(path: "chrome.sock")

    /// The version of the extension that comes with this app.
    static let bundledVersion: String? = folder.flatMap { folder in
        let data = try? Data(contentsOf: folder.appending(path: "manifest.json"))
        return data.flatMap { try? JSONDecoder().decode(Message.self, from: $0) }?.version
    }

    var isConnected: Bool { !clients.isEmpty }
    /// What the extension said it is when it connected last.
    private(set) var version: String?
    @ObservationIgnored private var didReload = false
    private var clients: Set<Int> = []
    @ObservationIgnored private var pages: [Page: (track: MediaSource.Track, at: Date)] = [:]
    @ObservationIgnored private var images: [Page: Data] = [:]
    @ObservationIgnored private var server: LocalServer?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let address: URL?
    @ObservationIgnored var onChange: () -> Void = {}

    /// - Parameter address: The socket the helper connects to. Without one nothing is listened to.
    init(address: URL?) {
        self.address = address
    }

    /// Chrome starts the app with the address of the extension. Such a copy never shows anything.
    public nonisolated static func helpIfAsked() {
        if CommandLine.arguments.dropFirst().first == origin { LocalServer.relay(to: socket) }
    }

    func start() {
        guard server == nil, let address, let server = LocalServer(at: address) else { return }
        self.server = server
        task = Task { [weak self] in
            for await event in server.events { self?.receive(event) }
        }
    }

    func stop() {
        task?.cancel()
        server?.stop()
        (server, clients, pages, images) = (nil, [], [:], [:])
    }

    func receive(_ event: LocalServer.Event) {
        switch event {
        case .closed(let client):
            clients.remove(client)
            pages = pages.filter { $0.key.client != client }
            images = images.filter { $0.key.client != client }
        case .message(let client, let data):
            guard let message = try? JSONDecoder().decode(Message.self, from: data) else { return }
            if !clients.contains(client) { clients.insert(client) }
            if message.type == "hello", let version = message.version, version.count < 20 {
                self.version = version
                // Chrome keeps the old files of an extension until it is told to look again.
                if version != Self.bundledVersion, !didReload {
                    didReload = true
                    send("reload", to: Page(client: client, id: 0))
                }
            }
            let page = message.id.map { Page(client: client, id: $0) }
            switch (message.type, page) {
            case ("state", let page?):
                pages[page] = message.state.flatMap { state in
                    guard pages[page] != nil || pages.count < 100, !state.title.isEmpty else { return nil }
                    return (Self.track(state, page: page, isInFront: message.front == true), Self.date(state.at))
                }
            case ("gone", let page?):
                (pages[page], images[page]) = (nil, nil)
            case ("image", let page?):
                guard pages[page] != nil, let image = message.image, image.count < 400_000 else { return }
                images[page] = Data(base64Encoded: image) ?? Data()
                return
            default: break
            }
        }
        onChange()
    }

    private static func track(_ state: Message.State, page: Page, isInFront: Bool) -> MediaSource.Track {
        MediaSource.Track(
            title: String(state.title.prefix(200)), artist: String(state.artist.prefix(200)),
            duration: MediaSource.seconds(state.duration), position: MediaSource.seconds(state.position),
            isPlaying: state.playing, volume: MediaSource.volume(state.volume), page: page,
            site: state.music ? .youTubeMusic : .youTube, isInFront: isInFront)
    }

    private static func date(_ milliseconds: Double) -> Date {
        let now = Date.now
        return min(max(Date(timeIntervalSince1970: milliseconds / 1000), now.addingTimeInterval(-120)), now)
    }

    /// What plays first, and of that the page in front.
    func tracks(on sites: [MediaSite]) -> [MediaSource.Track] {
        pages.sorted { ($0.key.client, $0.key.id) < ($1.key.client, $1.key.id) }.map(\.value)
            .filter { page in page.track.site.map(sites.contains) == true }
            .map { page in
                var track = page.track
                track.position = track.position(at: .now, checkedAt: page.at)
                return track
            }
            .sorted { rank($0) > rank($1) }
    }

    private func rank(_ track: MediaSource.Track) -> Int { (track.isPlaying ? 2 : 0) + (track.isInFront ? 1 : 0) }

    func send(_ command: MediaSource.Command, to page: Page) {
        switch command {
        case .playPause: send("playPause", to: page)
        case .next: send("next", to: page)
        case .previous: send("previous", to: page)
        case .seek(let seconds): send("seek", seconds, to: page)
        case .volume(let volume): send("volume", volume, to: page)
        }
    }

    func show(_ page: Page) { send("show", to: page) }

    private func send(_ action: String, _ value: Double? = nil, to page: Page) {
        guard let data = try? JSONEncoder().encode(Command(id: page.id, action: action, value: value)) else { return }
        server?.send(data, to: page.client)
    }

    /// A small picture of the video as it is now.
    func artwork(of page: Page) async -> NSImage? {
        images[page] = nil
        send("image", to: page)
        for _ in 0..<20 where images[page] == nil { try? await Task.sleep(for: .milliseconds(50)) }
        return images.removeValue(forKey: page).flatMap { NSImage(data: $0) }
    }
}

/// Tells Chrome where its helper is. Chrome reads that from a file in its own folder, which this app may only write
/// after the user has pressed Save for exactly that file.
enum ChromeHelper {
    nonisolated enum Problem: LocalizedError {
        case otherPlace, notInstalled

        var errorDescription: String? {
            switch self {
            case .otherPlace:
                "Chrome only looks in the suggested folder. Please leave the name and the folder as they are."
            case .notInstalled: "Move DynamicMac to the Applications folder and open it from there first."
            }
        }
    }

    private struct Manifest: Encodable {
        let name = ChromeLink.host
        let description = "Lets DynamicMac show and control what YouTube plays."
        let type = "stdio"
        let path: String
        let origins = [ChromeLink.origin]

        enum CodingKeys: String, CodingKey {
            case name, description, type, path
            case origins = "allowed_origins"
        }
    }

    static var path: String { Bundle.main.executableURL?.path(percentEncoded: false) ?? "" }

    static func manifest(path: String) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Manifest(path: path))
    }

    /// Returns the path that Chrome knows now, or `nil` when the user pressed Cancel.
    static func allow() throws -> String? {
        // macOS runs an app that was never moved from a place that changes each time.
        guard !path.contains("/AppTranslocation/") else { throw Problem.notInstalled }
        let chrome = URL.realHome
            .appending(path: "Library/Application Support/Google/Chrome", directoryHint: .isDirectory)
        let folder = chrome.appending(path: "NativeMessagingHosts", directoryHint: .isDirectory)
        let file = folder.appending(path: "\(ChromeLink.host).json", directoryHint: .notDirectory)
        // Until some app needs it, Chrome has no such folder. Then the folder is what gets saved.
        let isThere = FileManager.default.fileExists(atPath: folder.path(percentEncoded: false))
        let target = isThere ? file : folder
        let panel = NSSavePanel()
        panel.directoryURL = isThere ? folder : chrome
        panel.nameFieldStringValue = target.lastPathComponent
        panel.canCreateDirectories = false
        panel.message = "Press Save. This small file lets Chrome start DynamicMac's helper."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        guard url.standardizedFileURL.pathComponents == target.standardizedFileURL.pathComponents else {
            throw Problem.otherPlace
        }
        if !isThere { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false) }
        try manifest(path: path).write(to: isThere ? url : url.appending(path: file.lastPathComponent))
        return path
    }

    /// Chrome has no link to this page that other apps could open, so it is asked for a new tab.
    static func openExtensions() async {
        let chrome = MediaSource.chrome.bundleID
        Automation.launch(chrome)
        for _ in 0..<20 where !Automation.isRunning(chrome) { try? await Task.sleep(for: .milliseconds(200)) }
        guard await Automation.access(to: chrome, asking: true) == .granted else { return }
        _ = await Automation.run(
            """
            if (count windows) is 0 then make new window
            tell window 1 to make new tab with properties {URL:"chrome://extensions/"}
            activate
            """, in: chrome)
    }
}
