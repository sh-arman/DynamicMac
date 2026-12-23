import SwiftUI

public nonisolated enum Spacing {
    public static let hair: CGFloat = 2
    public static let tiny: CGFloat = 4
    public static let snug: CGFloat = 6
    public static let small: CGFloat = 8
    public static let medium: CGFloat = 12
    /// Inside a card of the island.
    public static let card: CGFloat = 14
    public static let large: CGFloat = 20
    public static let huge: CGFloat = 28
}

/// Sizes at the standard roundness. Views round their corners through `rounded`, `cardSurface` and `Look.radius`,
/// which apply the user's setting.
public nonisolated enum Radius {
    public static let badge: CGFloat = 6
    public static let small: CGFloat = 8
    public static let control: CGFloat = 10
    public static let card: CGFloat = 12
    /// A card inside a panel: the panel's radius minus the space between them.
    public static let widget: CGFloat = 18
    public static let panel: CGFloat = 30
}

extension Font {
    public static let pageTitle = Font.title.bold()
    public static let number = Font.system(size: 28, weight: .semibold, design: .rounded)
    /// The one large number of a card.
    public static let display = Font.system(size: 34, weight: .light)
    public static let cardTitle = Font.system(size: 14, weight: .semibold)
    /// The quiet lines of a card.
    public static let detail = Font.system(size: 12, weight: .medium)
    public static let control = Font.system(size: 13, weight: .medium)
    /// Text that must fit beside the notch.
    public static let compact = Font.system(size: 12, weight: .semibold)
    public static let badge = Font.system(size: 11, weight: .semibold)
    /// Clip previews in the island.
    public static let excerpt = Font.system(size: 11.5)
    public static let codeExcerpt = Font.system(size: 10, design: .monospaced)
    public static let largeSymbol = Font.system(size: 38)
}

/// How much the app moves.
public nonisolated enum MotionLevel: String, CaseIterable, Codable, Sendable {
    case off, subtle, full

    /// The Mac's Reduce Motion setting wins over the user's choice here.
    public func reduced(_ isReduced: Bool) -> MotionLevel { isReduced && self == .full ? .subtle : self }

    /// Opening has a little bounce. Closing has none, because the island must not get smaller than the notch.
    public func island(opens: Bool, speed: Double = 1) -> Animation? {
        switch self {
        case .off: nil
        case .subtle: .easeOut(duration: 0.15)
        case .full:
            (opens ? Animation.spring(duration: 0.42, bounce: 0.2) : .spring(duration: 0.34, bounce: 0)).speed(speed)
        }
    }

    public var quick: Animation? { self == .off ? nil : .easeOut(duration: 0.14) }
}
