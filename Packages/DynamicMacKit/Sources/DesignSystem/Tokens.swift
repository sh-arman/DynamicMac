import SwiftUI

public enum Spacing {
    public static let tiny: CGFloat = 4
    public static let small: CGFloat = 8
    public static let medium: CGFloat = 12
    public static let large: CGFloat = 20
}

public enum Radius {
    public static let small: CGFloat = 8
    public static let card: CGFloat = 12
    public static let panel: CGFloat = 26
}

public enum Motion {
    /// Springs normally, and only fades when the user reduces motion.
    public static func island(reduced: Bool) -> Animation {
        reduced ? .easeOut(duration: 0.15) : .spring(duration: 0.4, bounce: 0.18)
    }

    public static let quick = Animation.easeOut(duration: 0.14)
}
