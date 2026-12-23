import SwiftUI

/// The body of the island. From a notch it hangs from the top edge of the screen, and two curves lead outward into
/// that edge. A floating island is rounded all around.
nonisolated struct IslandShape: InsettableShape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    /// The width of each curve at the top. The body is this much narrower than its frame on both sides.
    var flare: CGFloat = 0
    var inset: CGFloat = 0

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(AnimatablePair(topRadius, bottomRadius), flare) }
        set { ((topRadius, bottomRadius), flare) = ((newValue.first.first, newValue.first.second), newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        // A spring can overshoot, and a negative radius would tear the shape.
        let flare = min(max(flare, 0), rect.width / 2, rect.height)
        let (left, right) = (rect.minX + flare, rect.maxX - flare)
        // Corners like the ones of the Mac's own windows start a little earlier than a circle.
        let limit = min((right - left) / 2, flare > 0 ? rect.height - flare : rect.height / 2)
        let top = flare > 0 ? 0 : min(max(topRadius, 0) * 1.25, limit)
        let bottom = min(max(bottomRadius, 0) * 1.25, limit)
        let pull = 0.36
        return Path { path in
            if flare > 0 {
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addCurve(
                    to: CGPoint(x: right, y: rect.minY + flare),
                    control1: CGPoint(x: right + flare * pull, y: rect.minY),
                    control2: CGPoint(x: right, y: rect.minY + flare * pull))
            } else {
                path.move(to: CGPoint(x: left + top, y: rect.minY))
                path.addLine(to: CGPoint(x: right - top, y: rect.minY))
                path.addCurve(
                    to: CGPoint(x: right, y: rect.minY + top),
                    control1: CGPoint(x: right - top * pull, y: rect.minY),
                    control2: CGPoint(x: right, y: rect.minY + top * pull))
            }
            path.addLine(to: CGPoint(x: right, y: rect.maxY - bottom))
            path.addCurve(
                to: CGPoint(x: right - bottom, y: rect.maxY),
                control1: CGPoint(x: right, y: rect.maxY - bottom * pull),
                control2: CGPoint(x: right - bottom * pull, y: rect.maxY))
            path.addLine(to: CGPoint(x: left + bottom, y: rect.maxY))
            path.addCurve(
                to: CGPoint(x: left, y: rect.maxY - bottom),
                control1: CGPoint(x: left + bottom * pull, y: rect.maxY),
                control2: CGPoint(x: left, y: rect.maxY - bottom * pull))
            if flare > 0 {
                path.addLine(to: CGPoint(x: left, y: rect.minY + flare))
                path.addCurve(
                    to: CGPoint(x: rect.minX, y: rect.minY),
                    control1: CGPoint(x: left, y: rect.minY + flare * pull),
                    control2: CGPoint(x: left - flare * pull, y: rect.minY))
            } else {
                path.addLine(to: CGPoint(x: left, y: rect.minY + top))
                path.addCurve(
                    to: CGPoint(x: left + top, y: rect.minY),
                    control1: CGPoint(x: left, y: rect.minY + top * pull),
                    control2: CGPoint(x: left + top * pull, y: rect.minY))
            }
            path.closeSubpath()
        }
    }

    func inset(by amount: CGFloat) -> IslandShape {
        var copy = self
        copy.inset += amount
        return copy
    }
}
