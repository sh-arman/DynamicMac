import SwiftUI

public struct DropletInfo: Identifiable, Sendable, Hashable {
    public enum Placement: Sendable {
        /// Has its own tab in the island.
        case page
        /// Is a card on the island's Home tab.
        case widget
    }

    public let id: String
    public let name: String
    public let symbol: String
    public let summary: String
    public let placement: Placement
    /// Whether a widget takes two columns until the user changes it.
    public let startsWide: Bool

    public init(
        id: String, name: String, symbol: String, summary: String, placement: Placement, startsWide: Bool = false
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.summary = summary
        self.placement = placement
        self.startsWide = startsWide
    }
}

/// What the closed island shows beside the notch.
public struct CompactStatus: Equatable {
    public let symbol: String
    public let text: String
    public let tint: Color

    public init(symbol: String, text: String, tint: Color) {
        self.symbol = symbol
        self.text = text
        self.tint = tint
    }
}

/// A module that appears in the island. It must do no work until `start` and none after `stop`.
public protocol Droplet: AnyObject {
    var info: DropletInfo { get }
    var status: CompactStatus? { get }
    func start()
    func stop()
    /// Told when the display goes to sleep and wakes up. Checks that nobody can see should pause.
    func setAwake(_ isAwake: Bool)
    func makeView() -> AnyView
}

extension Droplet {
    public var status: CompactStatus? { nil }
    public func setAwake(_ isAwake: Bool) {}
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
    public let duration: Duration
    public let priority: Priority
    /// After this it is not worth showing any more.
    public let expires: Date
    public let makeView: () -> AnyView

    public init(
        duration: Duration = .seconds(3), priority: Priority = .normal, expires: Date? = nil,
        makeView: @escaping () -> AnyView
    ) {
        self.duration = duration
        self.priority = priority
        self.expires = expires ?? .now.addingTimeInterval(priority.lifetime)
        self.makeView = makeView
    }

    public static func == (left: IslandNotice, right: IslandNotice) -> Bool { left.id == right.id }
}

/// The part of the island other modules may use.
public protocol IslandPresenting: AnyObject {
    func show(_ notice: IslandNotice)
    func open(page id: String?)
    func close()
}
