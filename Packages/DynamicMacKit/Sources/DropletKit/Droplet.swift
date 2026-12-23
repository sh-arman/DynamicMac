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
    func makeView() -> AnyView
}

extension Droplet {
    public var status: CompactStatus? { nil }
}

/// A short message that appears on its own and goes away again.
public struct IslandNotice: Identifiable {
    public let id = UUID()
    public let duration: Duration
    public let makeView: () -> AnyView

    public init(duration: Duration = .seconds(3), makeView: @escaping () -> AnyView) {
        self.duration = duration
        self.makeView = makeView
    }
}

/// The part of the island other modules may use.
public protocol IslandPresenting: AnyObject {
    func show(_ notice: IslandNotice)
    func open(page id: String?)
    func close()
}
