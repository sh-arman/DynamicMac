import CoreKit
import DropletKit
import Foundation

public typealias NoticeSettings = PreferenceStore<NoticePreferences>

/// How a kind of notice appears.
public nonisolated enum NoticeStyle: String, CaseIterable, Codable, Sendable {
    case off, brief, full
}

public nonisolated enum NoticeLength: String, CaseIterable, Codable, Sendable {
    case short, normal, long

    var factor: Double {
        switch self {
        case .short: 0.6
        case .normal: 1
        case .long: 2
        }
    }
}

public nonisolated struct NoticePreferences: Preferences {
    /// By kind. One that is missing opens fully.
    var styles: [String: NoticeStyle] = [:]
    public var sounds: Set<NoticeKind> = []
    public var sound = "Glass"
    public var length = NoticeLength.normal
    public var showsPreviews = true
    public var hasQuietHours = false
    /// Minutes after midnight.
    public var quietStart = 22 * 60
    public var quietEnd = 7 * 60
    /// Meetings and timers also in the quiet hours.
    public var allowsUrgent = true

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case styles = "noticeStyles"
        case sounds = "noticeSounds"
        case sound = "noticeSound"
        case length = "noticeLength"
        case showsPreviews = "noticePreviews"
        case hasQuietHours = "noticeQuietHours"
        case quietStart = "noticeQuietStart"
        case quietEnd = "noticeQuietEnd"
        case allowsUrgent = "noticeQuietAllowsUrgent"
    }

    public subscript(style kind: NoticeKind) -> NoticeStyle {
        get { styles[kind.rawValue] ?? .full }
        set { styles[kind.rawValue] = newValue }
    }

    func isQuiet(_ kind: NoticeKind, at date: Date, calendar: Calendar = .current) -> Bool {
        guard hasQuietHours, !(allowsUrgent && kind.priority == .urgent) else { return false }
        let time = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        return quietStart <= quietEnd
            ? (quietStart..<quietEnd).contains(minute) : minute >= quietStart || minute < quietEnd
    }
}

extension NoticeSettings {
    /// Until build 13 each feature had its own switch.
    private static var oldSwitches: [String: NoticeKind] {
        ["mailNotices": .mail, "clipboardShowsNotices": .copy, "mediaAnnounces": .song]
    }

    public static func migrated(in defaults: UserDefaults) -> NoticeSettings {
        let settings = NoticeSettings(defaults: defaults)
        for (key, kind) in oldSwitches where defaults.object(forKey: key) != nil {
            if !defaults.bool(forKey: key) { settings.values[style: kind] = .off }
            defaults.removeObject(forKey: key)
        }
        return settings
    }
}
