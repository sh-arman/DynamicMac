import AppKit
import Carbon

/// Controls the Music and Spotify apps through their public AppleScript interface.
struct MusicPlayer: Equatable {
    struct Track: Equatable {
        let title: String
        let artist: String
        let duration: Double
        let position: Double
        let isPlaying: Bool
    }

    enum Command: String {
        case playPause = "playpause"
        case next = "next track"
        case previous = "previous track"
    }

    let bundleID: String
    let name: String
    /// Spotify reports milliseconds, Music reports seconds.
    let durationScale: Double

    static let all = [
        MusicPlayer(bundleID: "com.apple.Music", name: "Music", durationScale: 1),
        MusicPlayer(bundleID: "com.spotify.client", name: "Spotify", durationScale: 0.001),
    ]

    /// Sending a script to a closed app would open it.
    var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }

    /// Off the main thread, because it waits while macOS shows its question.
    @concurrent nonisolated static func requestPermission(for bundleID: String) async -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, true) == noErr
    }

    func track() -> Track? {
        let result = run(
            """
            if player state is stopped then return {}
            return {name of current track, artist of current track, duration of current track, player position, ¬
                player state is playing}
            """)
        guard let result, result.numberOfItems == 5 else { return nil }
        return Track(
            title: result.atIndex(1)?.stringValue ?? "", artist: result.atIndex(2)?.stringValue ?? "",
            duration: (result.atIndex(3)?.doubleValue ?? 0) * durationScale,
            position: result.atIndex(4)?.doubleValue ?? 0, isPlaying: result.atIndex(5)?.booleanValue ?? false)
    }

    /// Spotify only offers a web address, and this app never uses the network.
    func artwork() -> NSImage? {
        guard bundleID == "com.apple.Music" else { return nil }
        return run("return raw data of artwork 1 of current track").flatMap { NSImage(data: $0.data) }
    }

    func send(_ command: Command) {
        _ = run(command.rawValue)
    }

    /// Only fixed scripts from this file run here. Nothing the user or a website supplies becomes part of one.
    private func run(_ body: String) -> NSAppleEventDescriptor? {
        guard isRunning else { return nil }
        let script = NSAppleScript(
            source: """
                with timeout of 2 seconds
                tell application id "\(bundleID)"
                \(body)
                end tell
                end timeout
                """)
        var error: NSDictionary?
        let result = script?.executeAndReturnError(&error)
        return error == nil ? result : nil
    }
}
