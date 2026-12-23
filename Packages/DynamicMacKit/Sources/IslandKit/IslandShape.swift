import SwiftUI

/// Flush with the top edge when it grows from the notch, rounded all around when it floats.
nonisolated struct IslandShape: InsettableShape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    var inset: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { (topRadius, bottomRadius) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(
            topLeadingRadius: topRadius, bottomLeadingRadius: bottomRadius, bottomTrailingRadius: bottomRadius,
            topTrailingRadius: topRadius, style: .continuous
        )
        .path(in: rect.insetBy(dx: inset, dy: inset))
    }

    func inset(by amount: CGFloat) -> IslandShape {
        var copy = self
        copy.inset += amount
        return copy
    }
}
