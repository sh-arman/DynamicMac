import AppKit
import SwiftUI

public struct DropletInfo: Identifiable, Sendable, Hashable {
    public enum Placement: Sendable {
        /// Has its own tab in the island.
        case page
        /// Is a card on the island's Home tab.
        case widget
        /// Is a round button at the top of the island. Its view is that button.
        case button
    }

    public let id: String
    public let name: String
    public let symbol: String
    public let summary: String
    public let placement: Placement
    /// Whether a widget takes two columns until the user changes it.
    public let startsWide: Bool
    /// The height of a narrow widget, in units of the grid.
    public let units: Int
    public let wideUnits: Int

    public init(
        id: String, name: String, symbol: String, summary: String, placement: Placement, startsWide: Bool = false,
        units: Int = 2, wideUnits: Int = 2
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.summary = summary
        self.placement = placement
        self.startsWide = startsWide
        self.units = units
        self.wideUnits = min(units, wideUnits)
    }

    public nonisolated func units(columns: Int) -> Int { columns > 1 ? wideUnits : units }
}

/// What the closed island shows beside the notch.
public struct CompactStatus: Equatable {
    public let symbol: String
    public let text: String
    public let tint: Color
    /// Shown in place of the symbol.
    public let artwork: NSImage?
    /// For music and video: shows bars in place of the text.
    public let isPlaying: Bool?
    /// The highest one is in front.
    public let importance: Int

    public init(
        symbol: String, text: String, tint: Color, artwork: NSImage? = nil, isPlaying: Bool? = nil, importance: Int = 0
    ) {
        self.symbol = symbol
        self.text = text
        self.tint = tint
        self.artwork = artwork
        self.isPlaying = isPlaying
        self.importance = importance
    }
}

/// A Droplet with something to say.
public struct IslandActivity: Identifiable, Equatable {
    /// The Droplet's id.
    public let id: String
    public let status: CompactStatus

    public init(id: String, status: CompactStatus) {
        self.id = id
        self.status = status
    }
}

/// A module that appears in the island. It must do no work until `start` and none after `stop`.
public protocol Droplet: AnyObject {
    var info: DropletInfo { get }
    var status: CompactStatus? { get }
    /// A number on the tab.
    var badge: Int? { get }
    /// Whether its card has something to show now. Without that it leaves the Home tab until it has.
    var hasContent: Bool { get }
    func start()
    func stop()
    /// Told when the display goes to sleep and wakes up. Checks that nobody can see should pause.
    func setAwake(_ isAwake: Bool)
    func makeView() -> AnyView
}

extension Droplet {
    public var status: CompactStatus? { nil }
    public var badge: Int? { nil }
    public var hasContent: Bool { true }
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
    /// For a notice that waits for the user to do something: whether that is done, so it can leave early.
    public let isDone: (() -> Bool)?
    public let makeView: () -> AnyView

    public init(
        duration: Duration = .seconds(3), priority: Priority = .normal, expires: Date? = nil,
        isDone: (() -> Bool)? = nil, makeView: @escaping () -> AnyView
    ) {
        self.isDone = isDone
        self.duration = duration
        self.priority = priority
        self.expires = expires ?? .now.addingTimeInterval(priority.lifetime)
        self.makeView = makeView
    }

    public static func == (left: IslandNotice, right: IslandNotice) -> Bool { left.id == right.id }
}

/// Gives the island the keyboard, for a text field that a button brings up. SwiftUI can compare this, unlike a closure.
public struct TakeKeyboardAction: Equatable {
    private weak var window: NSWindow?

    public init(window: NSWindow? = nil) { self.window = window }

    public func callAsFunction() { window?.makeKey() }
}

extension EnvironmentValues {
    @Entry public var takeKeyboard = TakeKeyboardAction()
}

/// The part of the island other modules may use.
public protocol IslandPresenting: AnyObject {
    func show(_ notice: IslandNotice)
    func open(page id: String?)
    func close()
}
