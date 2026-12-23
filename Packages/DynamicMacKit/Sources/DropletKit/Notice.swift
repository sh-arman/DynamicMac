import AppKit
import SwiftUI

/// What a notice is about. The user sets for each kind how it appears.
public nonisolated enum NoticeKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case meeting, timer, mail, battery, system, download, screenshot, copy, song

    public var id: String { rawValue }

    public var priority: IslandNotice.Priority {
        switch self {
        case .meeting, .timer: .urgent
        case .mail, .battery, .system, .download, .screenshot: .normal
        case .copy, .song: .low
        }
    }

    public var title: String {
        switch self {
        case .meeting: "Meetings and events"
        case .timer: "Timer"
        case .mail: "New mail"
        case .battery: "Battery and charger"
        case .system: "System warnings"
        case .download: "Downloads"
        case .screenshot: "Screenshots"
        case .copy: "Copies"
        case .song: "New song"
        }
    }

    public var symbol: String {
        switch self {
        case .meeting: "calendar"
        case .timer: "timer"
        case .mail: "envelope.fill"
        case .battery: "battery.75percent"
        case .system: "exclamationmark.triangle.fill"
        case .download: "arrow.down.circle.fill"
        case .screenshot: "camera.viewfinder"
        case .copy: "doc.on.clipboard.fill"
        case .song: "music.note"
        }
    }

    public var tint: Color {
        switch self {
        case .meeting: .cyan
        case .timer, .system: .orange
        case .mail, .copy, .download: .blue
        case .battery: .green
        case .screenshot: .purple
        case .song: .pink
        }
    }

    /// A few letters for the place beside the notch.
    func word(_ count: Int) -> String {
        if count > 1 { return "\(count) new" }
        return switch self {
        case .meeting: "Soon"
        case .timer: "Time"
        case .mail: "New mail"
        case .battery: "Battery"
        case .system: "Warning"
        case .download: "New file"
        case .screenshot, .copy: "Saved"
        case .song: "New song"
        }
    }

    /// Says what happened without any detail.
    public func summary(_ count: Int = 1) -> String {
        switch self {
        case .meeting: count > 1 ? "\(count) events start soon" : "An event starts soon"
        case .timer: "Time is up"
        case .mail: count > 1 ? "\(count) new messages" : "New message"
        case .battery: "The battery has changed"
        case .system: count > 1 ? "\(count) system warnings" : "System warning"
        case .download: count > 1 ? "\(count) new files" : "New file"
        case .screenshot: count > 1 ? "\(count) screenshots saved" : "Screenshot saved"
        case .copy: "Copy saved"
        case .song: "A new song plays"
        }
    }
}

/// A short message that appears on its own and goes away again.
public struct IslandNotice: Identifiable, Equatable {
    public nonisolated enum Priority: Int, Comparable, Sendable {
        /// A confirmation that means nothing a moment later.
        case low
        case normal
        /// Shown even while the island is open.
        case urgent

        public static func < (left: Priority, right: Priority) -> Bool { left.rawValue < right.rawValue }

        var lifetime: TimeInterval {
            switch self {
            case .low: 4
            case .normal: 600
            case .urgent: 3600
            }
        }
    }

    public let id = UUID()
    /// `nil` for the answer to something the user just did, which always appears.
    public let kind: NoticeKind?
    /// How many things it is about.
    public let count: Int
    public var duration: Duration
    public var priority: Priority
    /// After this it is not worth showing any more.
    public let expires: Date
    /// For a notice that waits for the user to do something: whether that is done, so it can leave early.
    public let isDone: (() -> Bool)?
    /// Shows all of it, for a notice that stands for several.
    public let open: (() -> Void)?
    /// Whether it stays beside the notch instead of opening.
    public var isBrief = false
    /// One that was interrupted makes no second sound.
    public var isSilent = false
    public let makeView: () -> AnyView

    public init(
        kind: NoticeKind? = nil, count: Int = 1, duration: Duration = .seconds(3), priority: Priority? = nil,
        expires: Date? = nil, isDone: (() -> Bool)? = nil, open: (() -> Void)? = nil,
        makeView: @escaping () -> AnyView
    ) {
        let priority = priority ?? kind?.priority ?? .normal
        self.kind = kind
        self.count = count
        self.isDone = isDone
        self.open = open
        self.duration = duration
        self.priority = priority
        self.expires = expires ?? .now.addingTimeInterval(priority.lifetime)
        self.makeView = makeView
    }

    /// What appears beside the notch.
    public var status: CompactStatus? {
        kind.map { CompactStatus(symbol: $0.symbol, text: $0.word(count), tint: $0.tint) }
    }

    public static func == (left: IslandNotice, right: IslandNotice) -> Bool { left.id == right.id }
}

extension EnvironmentValues {
    /// Whether a notice may show names, titles and other content.
    @Entry public var showsNoticePreview = true
}
