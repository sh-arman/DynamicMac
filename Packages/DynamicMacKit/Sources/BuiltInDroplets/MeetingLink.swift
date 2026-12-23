import Foundation

/// Finds the link that joins an online meeting.
nonisolated enum MeetingLink {
    private static let services = [
        "zoom.us": "Zoom", "zoom.com": "Zoom", "zoomgov.com": "Zoom", "meet.google.com": "Google Meet",
        "teams.microsoft.com": "Teams", "teams.live.com": "Teams", "webex.com": "Webex",
        "facetime.apple.com": "FaceTime",
        "whereby.com": "Whereby", "chime.aws": "Chime", "gotomeeting.com": "GoTo", "meet.jit.si": "Jitsi",
        "app.slack.com": "Slack", "discord.gg": "Discord",
    ]

    /// The address must belong to the service itself. An invitation can contain anything, and
    /// "zoom.us.example.com" is not Zoom.
    static func service(of url: URL) -> String? {
        guard url.scheme?.lowercased() == "https", let host = url.host()?.lowercased() else { return nil }
        return services.first { host == $0.key || host.hasSuffix("." + $0.key) }?.value
    }

    static func find(in url: URL?, _ texts: String?...) -> URL? {
        if let url, service(of: url) != nil { return url }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        for text in texts.compactMap({ $0?.prefix(20_000) }).map(String.init) {
            let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            if let link = matches.lazy.compactMap(\.url).first(where: { service(of: $0) != nil }) { return link }
        }
        return nil
    }
}
